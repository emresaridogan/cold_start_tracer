import 'package:cold_start_tracer/cold_start_tracer.dart';
import 'package:cold_start_tracer/src/process_start/process_start_reader_ffi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ColdStartTracer tracer;

  setUp(() => tracer = ColdStartTracer()..startSession());
  tearDown(() => tracer.dispose());

  test('records a completed span with non-negative duration', () {
    final id = tracer.startSpan(
      name: ' boot ',
      phase: ColdStartPhase.bootstrap,
    );
    expect(tracer.getReport().spans.single.status, TraceSpanStatus.running);

    tracer.endSpan(id);
    final span = tracer.getReport().spans.single;
    expect(span.name, 'boot');
    expect(span.status, TraceSpanStatus.completed);
    expect(span.durationMs, greaterThanOrEqualTo(0));
  });

  test('traceAsync marks failed span and rethrows', () async {
    await expectLater(
      tracer.traceAsync<void>(
        name: 'load',
        phase: ColdStartPhase.custom,
        action: () async => throw StateError('x'),
      ),
      throwsStateError,
    );
    expect(tracer.getReport().spans.single.status, TraceSpanStatus.failed);
  });

  test('TTID and TTFD are marked only once', () {
    tracer
      ..markTtid()
      ..markTtid()
      ..markTtfd()
      ..markTtfd();
    final report = tracer.getReport();
    expect(report.spans, hasLength(2));
    expect(report.ttfdMs, greaterThanOrEqualTo(report.ttidMs!));
  });

  test('stale span id from a previous session does not end a new span', () {
    final stale = tracer.startSpan(name: 'old', phase: ColdStartPhase.custom);
    tracer.startSession();
    final fresh = tracer.startSpan(name: 'new', phase: ColdStartPhase.custom);
    expect(fresh, isNot(stale));

    tracer.endSpan(stale);
    expect(tracer.getReport().spans.single.status, TraceSpanStatus.running);
  });

  test('bounds completed and active spans and reports truncation', () {
    final bounded = ColdStartTracer(maxSpans: 2)..startSession();
    addTearDown(bounded.dispose);
    for (var i = 0; i < 3; i++) {
      bounded.endSpan(
        bounded.startSpan(name: 's$i', phase: ColdStartPhase.custom),
      );
    }
    expect(bounded.getReport().spans.map((s) => s.name), ['s1', 's2']);
    expect(bounded.getReport().truncatedCount, 1);

    for (var i = 0; i < 3; i++) {
      bounded.startSpan(name: 'a$i', phase: ColdStartPhase.custom);
    }
    expect(bounded.getReport().truncatedCount, 2);
  });

  test('watchReport emits when a span starts', () async {
    final next = tracer.watchReport().first;
    tracer.startSpan(name: 'x', phase: ColdStartPhase.custom);
    expect((await next).spans, hasLength(1));
  });

  test('equal spans with differently ordered metadata share hashCode', () {
    const a = TraceSpan(
      id: '1',
      name: 'n',
      phase: ColdStartPhase.custom,
      startMs: 0,
      status: TraceSpanStatus.running,
      metadata: {'a': '1', 'b': '2'},
    );
    const b = TraceSpan(
      id: '1',
      name: 'n',
      phase: ColdStartPhase.custom,
      startMs: 0,
      status: TraceSpanStatus.running,
      metadata: {'b': '2', 'a': '1'},
    );
    expect(a, b);
    expect(a.hashCode, b.hashCode);
  });

  test('exporters produce JSON and console output', () {
    tracer.endSpan(
      tracer.startSpan(name: 'boot', phase: ColdStartPhase.bootstrap),
    );
    final report = tracer.getReport();
    expect(
      const ColdStartJsonExporter().toJsonString(report),
      contains('"name": "boot"'),
    );
    final console = const ColdStartConsoleExporter().format(
      report,
      labels: TracerExportLabels(
        reportTitle: 'Report',
        preMain: 'Pre-main',
        ttid: 'TTID',
        ttfd: 'TTFD',
        total: 'Total',
        notRecorded: '-',
        truncatedNotice: (c) => '$c truncated',
        anomalyLabel: (a) => a.name,
        phaseLabel: (p) => p.name,
        statusLabel: (s) => s.name,
        formatDuration: (ms) => '${ms.toStringAsFixed(1)} ms',
      ),
    );
    expect(console, contains('bootstrap  boot  completed'));
    expect(console, contains('TTID: -'));
  });

  test('traceSync records the span and returns the result', () {
    final value = tracer.traceSync(
      name: 'di',
      phase: ColdStartPhase.bootstrap,
      action: () => 42,
    );
    expect(value, 42);
    expect(tracer.getReport().spans.single.status, TraceSpanStatus.completed);

    expect(
      () => tracer.traceSync<void>(
        name: 'boom',
        phase: ColdStartPhase.custom,
        action: () => throw StateError('x'),
      ),
      throwsStateError,
    );
    expect(tracer.getReport().spans.last.status, TraceSpanStatus.failed);
  });

  test('markTtid uses the given wall-clock time', () async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final start = DateTime.parse(tracer.getReport().sessionStartTimestampIso);
    tracer.markTtid(at: start.add(const Duration(microseconds: 2500)));
    expect(tracer.getReport().ttidMs, closeTo(2.5, 0.001));
  });

  group('pre-main', () {
    ColdStartTracer withProbe(ProcessStartInfo info) {
      final t = ColdStartTracer(processStartProbe: _FakeProbe(info));
      addTearDown(t.dispose);
      return t..startSession();
    }

    test('is measured from process start and only on the first session', () {
      final t = withProbe(
        ProcessStartInfo(
          startTime: DateTime.now().subtract(const Duration(seconds: 1)),
        ),
      )..markTtid();
      final report = t.getReport();
      expect(report.preMainMs, closeTo(1000, 50));
      expect(report.ttidFromProcessStartMs, report.preMainMs! + report.ttidMs!);
      expect(report.isReliable, isTrue);

      t.startSession();
      expect(t.getReport().preMainMs, isNull);
    });

    test('is discarded for prewarmed launches', () {
      final report =
          withProbe(
            ProcessStartInfo(startTime: DateTime(2000), isPrewarmed: true),
          ).getReport();
      expect(report.preMainMs, isNull);
      expect(report.anomalies, {ColdStartAnomaly.prewarmed});
      expect(report.isReliable, isFalse);
    });

    test('is discarded when implausibly long', () {
      final report =
          withProbe(
            ProcessStartInfo(
              startTime: DateTime.now().subtract(const Duration(minutes: 5)),
            ),
          ).getReport();
      expect(report.preMainMs, isNull);
      expect(report.anomalies, {ColdStartAnomaly.preMainTooLong});
    });
  });

  test(
    'platform probe reads a plausible process start on this host',
    () {
      final info = const PlatformProcessStartProbe().read();
      final start = info.startTime;
      expect(start, isNotNull);
      expect(start!.isBefore(DateTime.now()), isTrue);
      expect(
        DateTime.now().difference(start),
        lessThan(const Duration(hours: 1)),
      );
    },
    testOn: 'mac-os || linux',
  );

  test('parses starttime from /proc stat with spaces in the command', () {
    const stat =
        '1234 (my app (x)) S 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 '
        '987654 20 21';
    expect(parseProcStatStartTicks(stat), 987654);
  });

  test('uses platform-specific _SC_CLK_TCK constant for Android vs Linux', () {
    expect(linuxScClkTck(isAndroid: true), 6);
    expect(linuxScClkTck(isAndroid: false), 2);
  });

  test('budget reports missing and exceeded metrics', () {
    tracer
      ..endSpan(tracer.startSpan(name: 'boot', phase: ColdStartPhase.bootstrap))
      ..markTtid();
    final violations = const ColdStartBudget(
      ttidMs: 100000,
      ttfdMs: 1000,
      spanMs: {'boot': -1},
    ).evaluate(tracer.getReport());

    expect(violations.map((v) => v.metric), [
      ColdStartMetric.ttfd,
      ColdStartMetric.span,
    ]);
    expect(violations.first.isMissing, isTrue);
    expect(violations.last.spanName, 'boot');
  });

  test('trace event exporter shifts spans by pre-main', () {
    const report = ColdStartReport(
      sessionStartTimestampIso: '2026-01-01T00:00:00.000Z',
      ttidMs: 30,
      ttfdMs: null,
      totalDurationMs: 30,
      preMainMs: 100,
      spans: [
        TraceSpan(
          id: '1',
          name: 'boot',
          phase: ColdStartPhase.bootstrap,
          startMs: 1,
          endMs: 11,
          durationMs: 10,
          status: TraceSpanStatus.completed,
        ),
        TraceSpan(
          id: '2',
          name: 'first_frame',
          phase: ColdStartPhase.ttid,
          startMs: 30,
          endMs: 30,
          durationMs: 0,
          status: TraceSpanStatus.completed,
        ),
      ],
    );
    final events =
        (const ColdStartTraceEventExporter().toJsonMap(report)['traceEvents']!
                as List<Map<String, Object?>>)
            .where((e) => e['ph'] != 'M')
            .toList();

    expect(events.map((e) => (e['name'], e['ph'], e['ts'], e['dur'])), [
      ('pre_main', 'X', 0, 100000),
      ('boot', 'X', 101000, 10000),
      ('first_frame', 'i', 130000, null),
    ]);
  });
}

final class _FakeProbe implements ProcessStartProbe {
  const _FakeProbe(this.info);

  final ProcessStartInfo info;

  @override
  ProcessStartInfo read() => info;
}
