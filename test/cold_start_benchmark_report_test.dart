import 'package:cold_start_tracer/cold_start_tracer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ColdStartReport makeReport({
    double preMain = 180,
    double ttid = 100,
    double? ttfd = 400,
    double firebaseMs = 50,
    Set<ColdStartAnomaly> anomalies = const <ColdStartAnomaly>{},
  }) {
    return ColdStartReport(
      sessionStartTimestampIso: '2026-12-17T10:00:00.000Z',
      preMainMs: preMain,
      ttidMs: ttid,
      ttfdMs: ttfd,
      totalDurationMs: ttfd ?? ttid,
      anomalies: anomalies,
      spans: [
        const TraceSpan(
          id: 'span_1',
          name: 'flutter_binding',
          phase: ColdStartPhase.binding,
          startMs: 0,
          endMs: 15,
          durationMs: 15,
          status: TraceSpanStatus.completed,
        ),
        TraceSpan(
          id: 'span_2',
          name: 'firebase_init',
          phase: ColdStartPhase.bootstrap,
          startMs: 15,
          endMs: 15 + firebaseMs,
          durationMs: firebaseMs,
          status: TraceSpanStatus.completed,
          metadata: const {'region': 'eu'},
        ),
        TraceSpan(
          id: 'span_3',
          name: 'first_frame',
          phase: ColdStartPhase.ttid,
          startMs: ttid,
          endMs: ttid,
          durationMs: 0,
          status: TraceSpanStatus.completed,
        ),
        if (ttfd != null)
          TraceSpan(
            id: 'span_4',
            name: 'feed_ttfd',
            phase: ColdStartPhase.ttfd,
            startMs: ttfd,
            endMs: ttfd,
            durationMs: 0,
            status: TraceSpanStatus.completed,
          ),
      ],
    );
  }

  test('ColdStartJsonExporter round-trips a ColdStartReport cleanly', () {
    const exporter = ColdStartJsonExporter();
    final original = makeReport(
      anomalies: const {ColdStartAnomaly.backgrounded},
    );
    final json = exporter.toJsonString(original);
    final parsed = exporter.fromJsonString(json);
    expect(parsed, original);
  });

  test('MetricSummary computes exact percentiles and dispersion', () {
    final summary = MetricSummary.fromValues(const [100, 200, 300, 400, 500])!;
    expect(summary.count, 5);
    expect(summary.min, 100);
    expect(summary.p50, 300);
    expect(summary.p90, closeTo(460, 0.001));
    expect(summary.p95, closeTo(480, 0.001));
    expect(summary.max, 500);
    expect(summary.mean, 300);
    expect(summary.stdDev, closeTo(141.42, 0.1));
    expect(MetricSummary.fromValues(const []), isNull);
  });

  test('benchmark summary excludes warmup and anomalous/non-COLD runs', () {
    final benchmark = ColdStartBenchmarkReport(
      generatedAtIso: '2026-12-17T10:00:00.000Z',
      mode: ColdStartBenchmarkMode.full,
      requestedRuns: 4,
      requestedWarmup: 1,
      runs: [
        ColdStartRunEntry(
          index: 1,
          isWarmup: true,
          launchState: 'COLD',
          osTotalTimeMs: 999,
          report: makeReport(
            preMain: 500,
            ttid: 300,
            ttfd: 900,
            firebaseMs: 250,
          ),
        ),
        ColdStartRunEntry(
          index: 1,
          launchState: 'COLD',
          osTotalTimeMs: 500,
          report: makeReport(
            preMain: 100,
            ttid: 100,
            ttfd: 300,
            firebaseMs: 40,
          ),
        ),
        ColdStartRunEntry(
          index: 2,
          launchState: 'COLD',
          osTotalTimeMs: 520,
          report: makeReport(
            preMain: 120,
            ttid: 110,
            ttfd: 330,
            firebaseMs: 50,
          ),
        ),
        ColdStartRunEntry(
          index: 3,
          launchState: 'WARM', // excluded: non-COLD
          osTotalTimeMs: 120,
          report: makeReport(preMain: 20, ttid: 20, ttfd: 50, firebaseMs: 5),
        ),
        ColdStartRunEntry(
          index: 4,
          launchState: 'COLD',
          osTotalTimeMs: 540,
          report: makeReport(
            preMain: 130,
            ttid: 120,
            ttfd: 360,
            anomalies: const {ColdStartAnomaly.backgrounded}, // excluded
          ),
        ),
      ],
    );

    final summary = benchmark.summary;
    expect(summary.totalRuns, 5);
    expect(summary.warmupRuns, 1);
    expect(summary.measuredRuns, 4);
    expect(summary.reliableRuns, 2);
    expect(summary.usedUnreliableFallback, isFalse);
    expect(summary.preMainMs!.p50, 110);
    expect(summary.ttfdFromProcessStartMs!.p50, 425);
    expect(summary.spanMs['firebase_init']!.p50, 45);
    expect(summary.osTotalTimeMs!.p50, 510);
  });

  test('benchmark summary falls back cleanly when 0 reliable runs exist', () {
    final benchmark = ColdStartBenchmarkReport(
      generatedAtIso: '2026-12-17T10:00:00.000Z',
      mode: ColdStartBenchmarkMode.full,
      runs: [
        ColdStartRunEntry(
          index: 1,
          launchState: 'WARM',
          osTotalTimeMs: 250,
          report: makeReport(preMain: 80, ttid: 90, ttfd: 200),
        ),
      ],
    );

    final summary = benchmark.summary;
    expect(summary.reliableRuns, 0);
    expect(summary.usedUnreliableFallback, isTrue);
    expect(summary.ttidMs!.p50, 90);
    expect(summary.representativeRunIndex, 0);
  });

  test(
    'fromJsonString auto-detects both single report and benchmark bundle',
    () {
      final singleJson = const ColdStartJsonExporter().toJsonString(
        makeReport(),
      );
      final wrapped = ColdStartBenchmarkReport.fromJsonString(singleJson);
      expect(wrapped.mode, ColdStartBenchmarkMode.full);
      expect(wrapped.runs, hasLength(1));
      expect(wrapped.summary.ttfdFromProcessStartMs!.p50, 580);

      final roundTripped = ColdStartBenchmarkReport.fromJsonString(
        wrapped.toJsonString(),
      );
      expect(roundTripped.runs, hasLength(1));
      expect(roundTripped.summary.ttfdFromProcessStartMs!.p50, 580);
    },
  );

  test('baseline diff categorizes improved, regressed and neutral metrics', () {
    final baseline = ColdStartBenchmarkReport.fromSingleReport(
      makeReport(preMain: 200, ttid: 100, ttfd: 400, firebaseMs: 60),
    );
    final current = ColdStartBenchmarkReport.fromSingleReport(
      makeReport(preMain: 150, ttid: 101, ttfd: 500, firebaseMs: 90),
    );

    final diff = ColdStartBaselineDiff.compare(
      current: current,
      baseline: baseline,
    );

    expect(diff.metrics['preMainMs']!.trend, DiffTrend.improved);
    expect(diff.metrics['preMainMs']!.deltaMs, -50);
    expect(diff.metrics['ttidMs']!.trend, DiffTrend.neutral);
    expect(diff.metrics['ttfdMs']!.trend, DiffTrend.regressed);
    expect(diff.spanDiffs['firebase_init']!.trend, DiffTrend.regressed);
    expect(diff.spanDiffs['firebase_init']!.deltaMs, 30);
  });

  test('benchmark budget evaluates full, basic, span and missing rules', () {
    final benchmark = ColdStartBenchmarkReport(
      generatedAtIso: '2026-12-17T10:00:00.000Z',
      mode: ColdStartBenchmarkMode.full,
      runs: [
        ColdStartRunEntry(
          index: 1,
          launchState: 'COLD',
          osTotalTimeMs: 700,
          report: makeReport(
            preMain: 180,
            ttid: 100,
            ttfd: null,
            firebaseMs: 80,
          ),
        ),
      ],
    );

    final fileBudget = ColdStartBenchmarkBudget.fromJsonString('''
    {
      "stat": "p50",
      "preMainMs": 200,
      "osTotalTimeMs": 650,
      "ttfdMs": 500,
      "spanMs": { "firebase_init": 100 }
    }
    ''');
    final merged = fileBudget.mergeWith(
      const ColdStartBenchmarkBudget(spanMs: {'firebase_init': 60}),
    );

    final result = merged.evaluate(benchmark);
    expect(result.passed, isFalse);
    expect(result.violations.map((v) => v.label).toSet(), {
      'OS TotalTime',
      'TTFD',
      'firebase_init',
    });
    final ttfdCheck = result.checks.firstWhere((c) => c.label == 'TTFD');
    expect(ttfdCheck.isMissing, isTrue);
    final preMainCheck = result.checks.firstWhere((c) => c.label == 'Pre-main');
    expect(preMainCheck.passed, isTrue);
  });
}
