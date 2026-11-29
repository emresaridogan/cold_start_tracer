import 'package:cold_start_tracer/cold_start_tracer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late InMemoryColdStartTracer tracer;

  setUp(() => tracer = InMemoryColdStartTracer()..startSession());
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
    final bounded = InMemoryColdStartTracer(maxSpans: 2)..startSession();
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
    final useCase = ExportColdStartReportUseCase(
      repository: tracer,
      formatter: const ColdStartConsoleExporter(),
    );
    expect(useCase.exportJson(), contains('"name": "boot"'));
    final console = useCase.exportConsole(
      labels: TracerExportLabels(
        reportTitle: 'Report',
        ttidLabel: 'TTID',
        ttfdLabel: 'TTFD',
        totalLabel: 'Total',
        notRecordedLabel: '-',
        truncatedNoticeBuilder: (c) => '$c truncated',
        phaseLabelBuilder: (p) => p.name,
        statusLabelBuilder: (s) => s.name,
        durationFormatter: (ms) => '${ms.toStringAsFixed(1)} ms',
      ),
    );
    expect(console, contains('bootstrap  boot  completed'));
    expect(console, contains('TTID: -'));
  });
}
