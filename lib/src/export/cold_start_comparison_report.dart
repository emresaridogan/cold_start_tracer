import 'dart:convert';

import 'cold_start_benchmark_report.dart';

/// Output language for [ColdStartComparisonReport] HTML rendering.
enum ComparisonLanguage {
  /// English (default).
  en,

  /// Turkish.
  tr,
}

/// Parses [ComparisonLanguage] from a CLI option string (`en` or `tr`).
ComparisonLanguage parseComparisonLanguage(String raw) {
  switch (raw.trim().toLowerCase()) {
    case 'en':
      return ComparisonLanguage.en;
    case 'tr':
      return ComparisonLanguage.tr;
    default:
      throw FormatException('Unknown --lang "$raw". Expected one of: en, tr.');
  }
}

/// How an A/B comparison was executed.
enum ComparisonSchedule {
  /// Sequential live measurement: all Before runs finish first, then all After runs.
  sequential,

  /// Alternating ABBA (`A, B, B, A, ...`) live measurement (legacy JSON compatibility).
  abba,

  /// Offline comparison built from two saved JSON reports.
  offline,
}

/// Source of the primary TTID or TTFD metric shown in a comparison.
enum ComparisonMetricSource {
  /// Measured by `ColdStartTracer` (rasterized frame + optional pre-main).
  tracer,

  /// Measured visually from Android `screenrecord` frames (zero app code).
  screenRecording,

  /// Measured via Android `am start -W TotalTime` / `ActivityTaskManager Displayed`.
  amStartTotalTime,

  /// Measured via Android `ActivityTaskManager Fully drawn` (`reportFullyDrawn()`).
  osFullyDrawn,

  /// Not recorded.
  none,
}

/// One metric row comparing Before vs After median and P90 values.
final class ComparisonMetricRow {
  /// Creates a comparison metric row.
  const ComparisonMetricRow({
    required this.key,
    required this.source,
    required this.beforeSummary,
    required this.afterSummary,
  });

  /// Canonical key (`ttfd`, `ttid`, `preMain`).
  final String key;

  /// How this metric was captured.
  final ComparisonMetricSource source;

  /// Aggregated stats for the Before build.
  final MetricSummary? beforeSummary;

  /// Aggregated stats for the After build.
  final MetricSummary? afterSummary;

  /// Whether both Before and After recorded this metric.
  bool get hasBoth => beforeSummary != null && afterSummary != null;

  /// Relative improvement percentage on P50 (`> 0` means faster, `< 0` means slower).
  double? get p50ImprovementPercent =>
      _improvementPct(beforeSummary?.p50, afterSummary?.p50);

  /// Relative improvement percentage on P90 (`> 0` means faster, `< 0` means slower).
  double? get p90ImprovementPercent =>
      _improvementPct(beforeSummary?.p90, afterSummary?.p90);

  /// Absolute delta in ms on P50 (`after - before`; negative is faster).
  double? get p50DeltaMs =>
      hasBoth ? afterSummary!.p50 - beforeSummary!.p50 : null;

  static double? _improvementPct(double? before, double? after) {
    if (before == null || after == null || before.abs() < 0.001) return null;
    return ((before - after) / before) * 100.0;
  }

  /// Serializes this row to JSON.
  Map<String, Object?> toJsonMap() => <String, Object?>{
    'key': key,
    'source': source.name,
    if (beforeSummary != null) 'before': beforeSummary!.toJsonMap(),
    if (afterSummary != null) 'after': afterSummary!.toJsonMap(),
    if (p50ImprovementPercent != null)
      'p50ImprovementPercent': _round2(p50ImprovementPercent!),
    if (p90ImprovementPercent != null)
      'p90ImprovementPercent': _round2(p90ImprovementPercent!),
  };
}

/// Complete Before-vs-After cold start comparison bundle (with optional filmstrips).
final class ColdStartComparisonReport {
  /// Creates a comparison report.
  const ColdStartComparisonReport({
    required this.generatedAtIso,
    required this.before,
    required this.after,
    this.title,
    this.subtitle,
    this.beforeLabel = 'Before',
    this.afterLabel = 'After',
    this.schedule = ComparisonSchedule.sequential,
    this.frameIntervalSeconds = 0.5,
    this.recordSeconds = 8.0,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Current comparison schema version.
  static const int currentSchemaVersion = 1;

  /// Schema version.
  final int schemaVersion;

  /// UTC ISO 8601 generation timestamp.
  final String generatedAtIso;

  /// Optional custom report title.
  final String? title;

  /// Optional extra subtitle details (e.g. `PROD backend · Splash → Login`).
  final String? subtitle;

  /// Label for the baseline / "before" variant (e.g. `Store`).
  final String beforeLabel;

  /// Label for the candidate / "after" variant (e.g. `New build`).
  final String afterLabel;

  /// Measurement schedule (`sequential`, `abba`, or `offline`).
  final ComparisonSchedule schedule;

  /// Filmstrip spacing in seconds (default `0.5`).
  final double frameIntervalSeconds;

  /// Screen recording window in seconds (default `8.0`).
  final double recordSeconds;

  /// Baseline benchmark measurements.
  final ColdStartBenchmarkReport before;

  /// New-build benchmark measurements.
  final ColdStartBenchmarkReport after;

  /// Generates a sequential schedule of length `2 * runsPerVariant`:
  /// all Before (`false`) runs first, followed by all After (`true`) runs.
  static List<bool> buildSequentialSchedule(int runsPerVariant) {
    return List<bool>.unmodifiable(<bool>[
      for (var i = 0; i < runsPerVariant; i++) false,
      for (var i = 0; i < runsPerVariant; i++) true,
    ]);
  }

  /// Generates an alternating ABBA sequence of length `2 * runsPerVariant`.
  ///
  /// `false` = Before (A), `true` = After (B).
  /// Example for `runsPerVariant = 4`: `[A, B, B, A, A, B, B, A]`.
  static List<bool> buildAbbaSchedule(int runsPerVariant) {
    final result = <bool>[];
    for (var i = 0; i < runsPerVariant; i++) {
      if (i.isEven) {
        result
          ..add(false)
          ..add(true);
      } else {
        result
          ..add(true)
          ..add(false);
      }
    }
    return List<bool>.unmodifiable(result);
  }

  /// Resolves the primary TTFD comparison row across Before & After.
  ComparisonMetricRow get ttfdRow {
    final b = before.summary;
    final a = after.summary;

    if (b.ttfdFromProcessStartMs != null && a.ttfdFromProcessStartMs != null) {
      return ComparisonMetricRow(
        key: 'ttfd',
        source: ComparisonMetricSource.tracer,
        beforeSummary: b.ttfdFromProcessStartMs,
        afterSummary: a.ttfdFromProcessStartMs,
      );
    }
    if (b.ttfdMs != null && a.ttfdMs != null) {
      return ComparisonMetricRow(
        key: 'ttfd',
        source: ComparisonMetricSource.tracer,
        beforeSummary: b.ttfdMs,
        afterSummary: a.ttfdMs,
      );
    }
    if (b.visualTtfdMs != null || a.visualTtfdMs != null) {
      return ComparisonMetricRow(
        key: 'ttfd',
        source: ComparisonMetricSource.screenRecording,
        beforeSummary: b.visualTtfdMs,
        afterSummary: a.visualTtfdMs,
      );
    }
    if (b.osFullyDrawnMs != null || a.osFullyDrawnMs != null) {
      return ComparisonMetricRow(
        key: 'ttfd',
        source: ComparisonMetricSource.osFullyDrawn,
        beforeSummary: b.osFullyDrawnMs,
        afterSummary: a.osFullyDrawnMs,
      );
    }
    return ComparisonMetricRow(
      key: 'ttfd',
      source: ComparisonMetricSource.none,
      beforeSummary: b.ttfdFromProcessStartMs ?? b.ttfdMs,
      afterSummary: a.ttfdFromProcessStartMs ?? a.ttfdMs,
    );
  }

  /// Resolves the primary TTID comparison row across Before & After.
  ComparisonMetricRow get ttidRow {
    final b = before.summary;
    final a = after.summary;

    if (b.ttidFromProcessStartMs != null && a.ttidFromProcessStartMs != null) {
      return ComparisonMetricRow(
        key: 'ttid',
        source: ComparisonMetricSource.tracer,
        beforeSummary: b.ttidFromProcessStartMs,
        afterSummary: a.ttidFromProcessStartMs,
      );
    }
    if (b.ttidMs != null && a.ttidMs != null) {
      return ComparisonMetricRow(
        key: 'ttid',
        source: ComparisonMetricSource.tracer,
        beforeSummary: b.ttidMs,
        afterSummary: a.ttidMs,
      );
    }
    if (b.osTotalTimeMs != null || a.osTotalTimeMs != null) {
      return ComparisonMetricRow(
        key: 'ttid',
        source: ComparisonMetricSource.amStartTotalTime,
        beforeSummary: b.osTotalTimeMs,
        afterSummary: a.osTotalTimeMs,
      );
    }
    return ComparisonMetricRow(
      key: 'ttid',
      source: ComparisonMetricSource.none,
      beforeSummary: b.ttidFromProcessStartMs ?? b.ttidMs,
      afterSummary: a.ttidFromProcessStartMs ?? a.ttidMs,
    );
  }

  /// Optional Pre-main row when both variants ran in Full tracer mode with Pre-main.
  ComparisonMetricRow? get preMainRow {
    final b = before.summary.preMainMs;
    final a = after.summary.preMainMs;
    if (b == null || a == null) return null;
    return ComparisonMetricRow(
      key: 'preMain',
      source: ComparisonMetricSource.tracer,
      beforeSummary: b,
      afterSummary: a,
    );
  }

  /// Serializes this comparison bundle to a JSON map.
  Map<String, Object?> toJsonMap() {
    final preMain = preMainRow;
    return <String, Object?>{
      'kind': 'comparison',
      'schemaVersion': schemaVersion,
      'generatedAtIso': generatedAtIso,
      if (title != null) 'title': title,
      if (subtitle != null) 'subtitle': subtitle,
      'beforeLabel': beforeLabel,
      'afterLabel': afterLabel,
      'schedule': schedule.name,
      'frameIntervalSeconds': frameIntervalSeconds,
      'recordSeconds': recordSeconds,
      'metrics': <String, Object?>{
        'ttfd': ttfdRow.toJsonMap(),
        'ttid': ttidRow.toJsonMap(),
        if (preMain != null) 'preMain': preMain.toJsonMap(),
      },
      'before': before.toJsonMap(),
      'after': after.toJsonMap(),
    };
  }

  /// Serializes this comparison bundle to a JSON string.
  String toJsonString({bool pretty = true}) {
    final map = toJsonMap();
    if (!pretty) return jsonEncode(map);
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert(map);
  }

  /// Parses a [ColdStartComparisonReport] from a JSON map.
  static ColdStartComparisonReport fromJsonMap(Map<String, Object?> map) {
    final beforeRaw = map['before'];
    final afterRaw = map['after'];
    if (beforeRaw is! Map<Object?, Object?> ||
        afterRaw is! Map<Object?, Object?>) {
      throw const FormatException(
        'Invalid comparison JSON: expected "before" and "after" benchmark objects.',
      );
    }

    final scheduleRaw = map['schedule'];
    final schedule = switch (scheduleRaw) {
      'offline' => ComparisonSchedule.offline,
      'abba' => ComparisonSchedule.abba,
      _ => ComparisonSchedule.sequential,
    };
    final intervalRaw = map['frameIntervalSeconds'];
    final recordRaw = map['recordSeconds'];
    final schemaRaw = map['schemaVersion'];

    return ColdStartComparisonReport(
      schemaVersion:
          schemaRaw is num ? schemaRaw.toInt() : currentSchemaVersion,
      generatedAtIso:
          map['generatedAtIso'] is String
              ? map['generatedAtIso']! as String
              : DateTime.now().toUtc().toIso8601String(),
      title: map['title'] is String ? map['title']! as String : null,
      subtitle: map['subtitle'] is String ? map['subtitle']! as String : null,
      beforeLabel:
          map['beforeLabel'] is String
              ? map['beforeLabel']! as String
              : 'Before',
      afterLabel:
          map['afterLabel'] is String ? map['afterLabel']! as String : 'After',
      schedule: schedule,
      frameIntervalSeconds: intervalRaw is num ? intervalRaw.toDouble() : 0.5,
      recordSeconds: recordRaw is num ? recordRaw.toDouble() : 8.0,
      before: ColdStartBenchmarkReport.fromJsonMap(_stringKeyedMap(beforeRaw)),
      after: ColdStartBenchmarkReport.fromJsonMap(_stringKeyedMap(afterRaw)),
    );
  }

  /// Parses a [ColdStartComparisonReport] from a JSON string.
  static ColdStartComparisonReport fromJsonString(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<Object?, Object?>) {
      throw const FormatException(
        'Expected JSON object for comparison report.',
      );
    }
    return fromJsonMap(_stringKeyedMap(decoded));
  }
}

double _round2(double v) => (v * 100).roundToDouble() / 100.0;

Map<String, Object?> _stringKeyedMap(Map<Object?, Object?> raw) {
  return <String, Object?>{
    for (final entry in raw.entries)
      if (entry.key is String) entry.key! as String: entry.value,
  };
}
