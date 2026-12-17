import 'dart:convert';
import 'dart:math' as math;

import '../core/cold_start_report.dart';
import 'cold_start_json_exporter.dart';

/// Collection mode for a [ColdStartBenchmarkReport].
enum ColdStartBenchmarkMode {
  /// App had `ColdStartTracer` enabled and emitted pre-main, TTID/TTFD and spans.
  full,

  /// Zero-setup mode using Android OS launch timings (`am start -W` / `Displayed`).
  basic,
}

/// Flutter build mode used for a benchmark run.
enum ColdStartBuildMode {
  /// `flutter build apk --release`
  release,

  /// `flutter build apk --profile`
  profile,

  /// `flutter build apk --debug`
  debug,

  /// Unknown or unspecified (e.g. pre-installed APK or raw JSON input).
  unknown,
}

/// Aggregate statistic used for summaries, baseline diffs, and CI budgets.
enum ColdStartMetricStat {
  /// 50th percentile (median).
  p50,

  /// 90th percentile.
  p90,

  /// 95th percentile.
  p95,

  /// Maximum value.
  max,

  /// Minimum value.
  min,

  /// Arithmetic mean.
  mean,
}

/// Device, build, and VCS metadata captured alongside a benchmark.
final class ColdStartEnvironment {
  /// Creates environment metadata.
  const ColdStartEnvironment({
    this.platform = 'android',
    this.deviceId,
    this.deviceManufacturer,
    this.deviceModel,
    this.osVersion,
    this.apiLevel,
    this.abi,
    this.isEmulator = false,
    this.buildMode = ColdStartBuildMode.unknown,
    this.packageName,
    this.activityName,
    this.gitBranch,
    this.gitCommit,
    this.gitDirty = false,
  });

  /// Target platform (e.g. `android`).
  final String platform;

  /// ADB serial or device identifier.
  final String? deviceId;

  /// Hardware manufacturer (e.g. `Google`, `Samsung`).
  final String? deviceManufacturer;

  /// Device model (e.g. `Pixel 8`).
  final String? deviceModel;

  /// OS version string (e.g. `15`).
  final String? osVersion;

  /// Android API level (e.g. `35`).
  final int? apiLevel;

  /// Primary CPU ABI (e.g. `arm64-v8a`).
  final String? abi;

  /// Whether the target device was detected as an emulator.
  final bool isEmulator;

  /// Flutter build mode.
  final ColdStartBuildMode buildMode;

  /// Android applicationId / package name.
  final String? packageName;

  /// Launched Android activity component.
  final String? activityName;

  /// Active git branch, if inside a git repository.
  final String? gitBranch;

  /// Short git commit hash, if inside a git repository.
  final String? gitCommit;

  /// Whether the git working tree had uncommitted changes.
  final bool gitDirty;

  /// Human-readable device label (e.g. `Google Pixel 8`).
  String? get deviceDisplayName {
    final model = deviceModel?.trim();
    final manufacturer = deviceManufacturer?.trim();
    if (model == null || model.isEmpty) {
      return manufacturer == null || manufacturer.isEmpty
          ? deviceId
          : manufacturer;
    }
    if (manufacturer == null ||
        manufacturer.isEmpty ||
        model.toLowerCase().startsWith(manufacturer.toLowerCase())) {
      return model;
    }
    return '$manufacturer $model';
  }

  /// Serializes environment metadata to a JSON map.
  Map<String, Object?> toJsonMap() {
    return <String, Object?>{
      'platform': platform,
      if (deviceId != null) 'deviceId': deviceId,
      if (deviceManufacturer != null) 'deviceManufacturer': deviceManufacturer,
      if (deviceModel != null) 'deviceModel': deviceModel,
      if (osVersion != null) 'osVersion': osVersion,
      if (apiLevel != null) 'apiLevel': apiLevel,
      if (abi != null) 'abi': abi,
      'isEmulator': isEmulator,
      'buildMode': buildMode.name,
      if (packageName != null) 'packageName': packageName,
      if (activityName != null) 'activityName': activityName,
      if (gitBranch != null) 'gitBranch': gitBranch,
      if (gitCommit != null) 'gitCommit': gitCommit,
      if (gitCommit != null) 'gitDirty': gitDirty,
    };
  }

  /// Parses environment metadata from a JSON map.
  static ColdStartEnvironment fromJsonMap(Map<String, Object?> map) {
    final apiRaw = map['apiLevel'];
    return ColdStartEnvironment(
      platform: _optionalString(map['platform']) ?? 'android',
      deviceId: _optionalString(map['deviceId']),
      deviceManufacturer: _optionalString(map['deviceManufacturer']),
      deviceModel: _optionalString(map['deviceModel']),
      osVersion: _optionalString(map['osVersion']),
      apiLevel: apiRaw is num ? apiRaw.toInt() : null,
      abi: _optionalString(map['abi']),
      isEmulator: map['isEmulator'] == true,
      buildMode: _parseBuildMode(_optionalString(map['buildMode'])),
      packageName: _optionalString(map['packageName']),
      activityName: _optionalString(map['activityName']),
      gitBranch: _optionalString(map['gitBranch']),
      gitCommit: _optionalString(map['gitCommit']),
      gitDirty: map['gitDirty'] == true,
    );
  }
}

/// A single thumbnail captured from an Android screen recording during cold start.
final class FilmstripFrame {
  /// Creates a filmstrip thumbnail.
  const FilmstripFrame({required this.offsetMs, required this.jpegBase64});

  /// Time offset in milliseconds relative to app launch (`0` = Home screen at launch).
  final double offsetMs;

  /// Base64-encoded JPEG image bytes.
  final String jpegBase64;

  /// Serializes this frame to a JSON map.
  Map<String, Object?> toJsonMap() => <String, Object?>{
    'offsetMs': _roundMs(offsetMs),
    'jpegBase64': jpegBase64,
  };

  /// Parses a frame from a JSON map.
  static FilmstripFrame fromJsonMap(Map<String, Object?> map) {
    final offset = _optionalDouble(map['offsetMs']);
    final b64 = _optionalString(map['jpegBase64']);
    if (offset == null || b64 == null) {
      throw const FormatException('Invalid FilmstripFrame entry.');
    }
    return FilmstripFrame(offsetMs: offset, jpegBase64: b64);
  }
}

/// One app launch recorded during a benchmark run.
final class ColdStartRunEntry {
  /// Creates a single run entry.
  const ColdStartRunEntry({
    required this.index,
    this.isWarmup = false,
    this.launchState,
    this.osTotalTimeMs,
    this.osWaitTimeMs,
    this.osDisplayedMs,
    this.osFullyDrawnMs,
    this.visualTtfdMs,
    this.filmstrip = const <FilmstripFrame>[],
    this.report,
    this.error,
  });

  /// 1-based run number within its phase (warmup or measured).
  final int index;

  /// Whether this launch was a discarded warmup run.
  final bool isWarmup;

  /// Android `am start -W` LaunchState (`COLD`, `WARM`, `HOT`, etc.).
  final String? launchState;

  /// Android `am start -W` `TotalTime` in milliseconds.
  final double? osTotalTimeMs;

  /// Android `am start -W` `WaitTime` in milliseconds.
  final double? osWaitTimeMs;

  /// Android `ActivityTaskManager` `Displayed` timing in milliseconds (OS TTID).
  final double? osDisplayedMs;

  /// Android `ActivityTaskManager` `Fully drawn` timing in milliseconds (OS TTFD).
  final double? osFullyDrawnMs;

  /// Visual TTFD detected from Android screen recording (launch → settled frame).
  final double? visualTtfdMs;

  /// Filmstrip JPEG thumbnails captured during this launch.
  final List<FilmstripFrame> filmstrip;

  /// In-app `ColdStartReport` when running in [ColdStartBenchmarkMode.full].
  final ColdStartReport? report;

  /// Error message if the run failed or timed out.
  final String? error;

  /// Whether OS reported a cold start (or no launch state was reported).
  bool get isColdLaunch =>
      launchState == null || launchState!.toUpperCase() == 'COLD';

  /// Whether this run failed to produce usable data.
  bool get hasFailed => error != null;

  /// Whether this run is suitable for reliable statistical aggregation.
  bool get isReliable {
    if (isWarmup || hasFailed || !isColdLaunch) return false;
    final inner = report;
    if (inner != null && !inner.isReliable) return false;
    return inner != null ||
        osTotalTimeMs != null ||
        osDisplayedMs != null ||
        visualTtfdMs != null;
  }

  /// Diagnostic warnings for this individual run.
  List<String> get warnings {
    final items = <String>[];
    if (error != null) items.add(error!);
    if (!isColdLaunch) {
      items.add('OS reported LaunchState=$launchState instead of COLD');
    }
    final inner = report;
    if (inner != null) {
      for (final anomaly in inner.anomalies) {
        items.add('Anomaly: ${anomaly.name}');
      }
      if (inner.truncatedCount > 0) {
        items.add(
          '${inner.truncatedCount} span(s) dropped (span limit reached)',
        );
      }
    }
    return items;
  }

  /// Effective TTID for this run (Cold TTID if tracer + pre-main, else tracer TTID, else OS TotalTime/Displayed).
  double? effectiveTtidMs(ColdStartBenchmarkMode mode) {
    if (mode == ColdStartBenchmarkMode.full && report != null) {
      return report!.ttidFromProcessStartMs ??
          report!.ttidMs ??
          osTotalTimeMs ??
          osDisplayedMs;
    }
    return osTotalTimeMs ?? osDisplayedMs;
  }

  /// Effective TTFD for this run (Cold TTFD if tracer + pre-main, else tracer TTFD, else Visual TTFD, else OS Fully drawn).
  double? effectiveTtfdMs(ColdStartBenchmarkMode mode) {
    if (mode == ColdStartBenchmarkMode.full && report != null) {
      return report!.ttfdFromProcessStartMs ??
          report!.ttfdMs ??
          visualTtfdMs ??
          osFullyDrawnMs;
    }
    return visualTtfdMs ?? osFullyDrawnMs;
  }

  /// Primary scalar metric for ordering and representative run selection.
  double? primaryMetricMs(ColdStartBenchmarkMode mode) {
    return effectiveTtfdMs(mode) ?? effectiveTtidMs(mode) ?? osWaitTimeMs;
  }

  /// Serializes this run entry to a JSON map.
  Map<String, Object?> toJsonMap() {
    return <String, Object?>{
      'index': index,
      'isWarmup': isWarmup,
      if (launchState != null) 'launchState': launchState,
      if (osTotalTimeMs != null) 'osTotalTimeMs': _roundMs(osTotalTimeMs!),
      if (osWaitTimeMs != null) 'osWaitTimeMs': _roundMs(osWaitTimeMs!),
      if (osDisplayedMs != null) 'osDisplayedMs': _roundMs(osDisplayedMs!),
      if (osFullyDrawnMs != null) 'osFullyDrawnMs': _roundMs(osFullyDrawnMs!),
      if (visualTtfdMs != null) 'visualTtfdMs': _roundMs(visualTtfdMs!),
      if (filmstrip.isNotEmpty)
        'filmstrip': filmstrip
            .map((f) => f.toJsonMap())
            .toList(growable: false),
      if (report != null)
        'report': const ColdStartJsonExporter().toJsonMap(report!),
      if (error != null) 'error': error,
    };
  }

  /// Parses a run entry from a JSON map.
  static ColdStartRunEntry fromJsonMap(Map<String, Object?> map) {
    final indexRaw = map['index'];
    final reportRaw = map['report'];
    ColdStartReport? parsedReport;
    if (reportRaw is Map<Object?, Object?>) {
      parsedReport = const ColdStartJsonExporter().fromJsonMap(
        _stringKeyedMap(reportRaw),
      );
    }
    final rawFilmstrip = map['filmstrip'];
    final filmstrip = <FilmstripFrame>[];
    if (rawFilmstrip is List<Object?>) {
      for (final item in rawFilmstrip) {
        if (item is Map<Object?, Object?>) {
          filmstrip.add(FilmstripFrame.fromJsonMap(_stringKeyedMap(item)));
        }
      }
    }
    return ColdStartRunEntry(
      index: indexRaw is num ? indexRaw.toInt() : 1,
      isWarmup: map['isWarmup'] == true,
      launchState: _optionalString(map['launchState']),
      osTotalTimeMs: _optionalDouble(map['osTotalTimeMs']),
      osWaitTimeMs: _optionalDouble(map['osWaitTimeMs']),
      osDisplayedMs: _optionalDouble(map['osDisplayedMs']),
      osFullyDrawnMs: _optionalDouble(map['osFullyDrawnMs']),
      visualTtfdMs: _optionalDouble(map['visualTtfdMs']),
      filmstrip: List<FilmstripFrame>.unmodifiable(filmstrip),
      report: parsedReport,
      error: _optionalString(map['error']),
    );
  }
}

/// Descriptive statistics over a non-empty list of millisecond measurements.
final class MetricSummary {
  /// Creates a metric summary.
  const MetricSummary({
    required this.count,
    required this.min,
    required this.p50,
    required this.p90,
    required this.p95,
    required this.max,
    required this.mean,
    required this.stdDev,
  });

  /// Number of samples included.
  final int count;

  /// Minimum sample in ms.
  final double min;

  /// Median (50th percentile) in ms.
  final double p50;

  /// 90th percentile in ms.
  final double p90;

  /// 95th percentile in ms.
  final double p95;

  /// Maximum sample in ms.
  final double max;

  /// Arithmetic mean in ms.
  final double mean;

  /// Population standard deviation in ms.
  final double stdDev;

  /// Computes a [MetricSummary] from [values], or `null` if empty.
  static MetricSummary? fromValues(List<double> values) {
    if (values.isEmpty) return null;
    final sorted = List<double>.of(values)..sort();
    final count = sorted.length;
    var sum = 0.0;
    for (final v in sorted) {
      sum += v;
    }
    final mean = sum / count;
    var varianceSum = 0.0;
    for (final v in sorted) {
      final delta = v - mean;
      varianceSum += delta * delta;
    }
    final stdDev = math.sqrt(varianceSum / count);

    return MetricSummary(
      count: count,
      min: sorted.first,
      p50: _percentile(sorted, 0.50),
      p90: _percentile(sorted, 0.90),
      p95: _percentile(sorted, 0.95),
      max: sorted.last,
      mean: mean,
      stdDev: stdDev,
    );
  }

  /// Returns the requested aggregate statistic.
  double valueFor(ColdStartMetricStat stat) => switch (stat) {
    ColdStartMetricStat.p50 => p50,
    ColdStartMetricStat.p90 => p90,
    ColdStartMetricStat.p95 => p95,
    ColdStartMetricStat.max => max,
    ColdStartMetricStat.min => min,
    ColdStartMetricStat.mean => mean,
  };

  /// Serializes this summary to a JSON map.
  Map<String, Object?> toJsonMap() {
    return <String, Object?>{
      'count': count,
      'min': _roundMs(min),
      'p50': _roundMs(p50),
      'p90': _roundMs(p90),
      'p95': _roundMs(p95),
      'max': _roundMs(max),
      'mean': _roundMs(mean),
      'stdDev': _roundMs(stdDev),
    };
  }

  static double _percentile(List<double> sorted, double p) {
    if (sorted.length == 1) return sorted.first;
    final rank = p * (sorted.length - 1);
    final lower = rank.floor();
    final upper = rank.ceil();
    if (lower == upper) return sorted[lower];
    final fraction = rank - lower;
    return sorted[lower] + (sorted[upper] - sorted[lower]) * fraction;
  }
}

/// Aggregated statistics across all runs in a [ColdStartBenchmarkReport].
final class ColdStartBenchmarkSummary {
  /// Creates a benchmark summary.
  const ColdStartBenchmarkSummary({
    required this.totalRuns,
    required this.warmupRuns,
    required this.measuredRuns,
    required this.reliableRuns,
    required this.failedRuns,
    required this.usedUnreliableFallback,
    this.preMainMs,
    this.ttidMs,
    this.ttfdMs,
    this.ttidFromProcessStartMs,
    this.ttfdFromProcessStartMs,
    this.osTotalTimeMs,
    this.osWaitTimeMs,
    this.osFullyDrawnMs,
    this.visualTtfdMs,
    this.spanMs = const <String, MetricSummary>{},
    this.representativeRunIndex,
  });

  /// Total launches executed (warmup + measured).
  final int totalRuns;

  /// Number of warmup launches excluded from statistics.
  final int warmupRuns;

  /// Number of non-warmup launches.
  final int measuredRuns;

  /// Number of non-warmup runs that passed all reliability checks.
  final int reliableRuns;

  /// Number of non-warmup runs that errored or timed out.
  final int failedRuns;

  /// True when 0 reliable runs existed and unreliable runs were used as fallback.
  final bool usedUnreliableFallback;

  /// Pre-main summary across included runs.
  final MetricSummary? preMainMs;

  /// Session-relative TTID summary across included runs.
  final MetricSummary? ttidMs;

  /// Session-relative TTFD summary across included runs.
  final MetricSummary? ttfdMs;

  /// Process-start TTID summary across included runs.
  final MetricSummary? ttidFromProcessStartMs;

  /// Process-start TTFD summary across included runs.
  final MetricSummary? ttfdFromProcessStartMs;

  /// Android OS `TotalTime` summary across included runs.
  final MetricSummary? osTotalTimeMs;

  /// Android OS `WaitTime` summary across included runs.
  final MetricSummary? osWaitTimeMs;

  /// Android OS `Fully drawn` (OS TTFD) summary across included runs.
  final MetricSummary? osFullyDrawnMs;

  /// Screen-recording Visual TTFD summary across included runs.
  final MetricSummary? visualTtfdMs;

  /// Per-span duration summary keyed by span name.
  final Map<String, MetricSummary> spanMs;

  /// Index into [ColdStartBenchmarkReport.runs] closest to the median launch.
  final int? representativeRunIndex;

  /// Looks up a top-level metric summary by canonical key.
  MetricSummary? metricByKey(String key) => switch (key) {
    'preMainMs' => preMainMs,
    'ttidMs' => ttidMs,
    'ttfdMs' => ttfdMs,
    'ttidFromProcessStartMs' => ttidFromProcessStartMs,
    'ttfdFromProcessStartMs' => ttfdFromProcessStartMs,
    'osTotalTimeMs' => osTotalTimeMs,
    'osWaitTimeMs' => osWaitTimeMs,
    'osFullyDrawnMs' => osFullyDrawnMs,
    'visualTtfdMs' => visualTtfdMs,
    _ => null,
  };

  /// Serializes this summary to a JSON map.
  Map<String, Object?> toJsonMap() {
    return <String, Object?>{
      'totalRuns': totalRuns,
      'warmupRuns': warmupRuns,
      'measuredRuns': measuredRuns,
      'reliableRuns': reliableRuns,
      'failedRuns': failedRuns,
      'usedUnreliableFallback': usedUnreliableFallback,
      if (representativeRunIndex != null)
        'representativeRunIndex': representativeRunIndex,
      if (preMainMs != null) 'preMainMs': preMainMs!.toJsonMap(),
      if (ttidMs != null) 'ttidMs': ttidMs!.toJsonMap(),
      if (ttfdMs != null) 'ttfdMs': ttfdMs!.toJsonMap(),
      if (ttidFromProcessStartMs != null)
        'ttidFromProcessStartMs': ttidFromProcessStartMs!.toJsonMap(),
      if (ttfdFromProcessStartMs != null)
        'ttfdFromProcessStartMs': ttfdFromProcessStartMs!.toJsonMap(),
      if (osTotalTimeMs != null) 'osTotalTimeMs': osTotalTimeMs!.toJsonMap(),
      if (osWaitTimeMs != null) 'osWaitTimeMs': osWaitTimeMs!.toJsonMap(),
      if (osFullyDrawnMs != null) 'osFullyDrawnMs': osFullyDrawnMs!.toJsonMap(),
      if (visualTtfdMs != null) 'visualTtfdMs': visualTtfdMs!.toJsonMap(),
      if (spanMs.isNotEmpty)
        'spanMs': <String, Object?>{
          for (final entry in spanMs.entries)
            entry.key: entry.value.toJsonMap(),
        },
    };
  }
}

/// Multi-run cold start benchmark bundle with metadata and aggregate statistics.
final class ColdStartBenchmarkReport {
  /// Creates a benchmark report.
  const ColdStartBenchmarkReport({
    required this.generatedAtIso,
    required this.mode,
    required this.runs,
    this.environment = const ColdStartEnvironment(),
    this.requestedRuns = 1,
    this.requestedWarmup = 0,
    this.schemaVersion = currentSchemaVersion,
  });

  /// Wraps a single [ColdStartReport] into a 1-run benchmark bundle.
  factory ColdStartBenchmarkReport.fromSingleReport(
    ColdStartReport report, {
    ColdStartEnvironment environment = const ColdStartEnvironment(),
  }) {
    return ColdStartBenchmarkReport(
      generatedAtIso: report.sessionStartTimestampIso,
      mode: ColdStartBenchmarkMode.full,
      environment: environment,
      requestedRuns: 1,
      requestedWarmup: 0,
      runs: List<ColdStartRunEntry>.unmodifiable(<ColdStartRunEntry>[
        ColdStartRunEntry(index: 1, report: report),
      ]),
    );
  }

  /// Current JSON schema version.
  static const int currentSchemaVersion = 1;

  /// JSON schema version for forward compatibility.
  final int schemaVersion;

  /// UTC ISO 8601 timestamp when the benchmark report was created.
  final String generatedAtIso;

  /// Measurement mode (`full` with `ColdStartTracer`, or zero-setup `basic`).
  final ColdStartBenchmarkMode mode;

  /// Target device, build, and git metadata.
  final ColdStartEnvironment environment;

  /// All executed runs (warmup runs first, followed by measured runs).
  final List<ColdStartRunEntry> runs;

  /// Configured measured run count.
  final int requestedRuns;

  /// Configured warmup run count.
  final int requestedWarmup;

  /// Computes aggregate statistics across runs.
  ColdStartBenchmarkSummary get summary {
    var warmupRuns = 0;
    var measuredRuns = 0;
    var failedRuns = 0;
    final reliable = <ColdStartRunEntry>[];
    final nonWarmupWithData = <ColdStartRunEntry>[];

    for (final run in runs) {
      if (run.isWarmup) {
        warmupRuns++;
        continue;
      }
      measuredRuns++;
      if (run.hasFailed) {
        failedRuns++;
        continue;
      }
      if (run.isReliable) {
        reliable.add(run);
      }
      if (run.report != null ||
          run.osTotalTimeMs != null ||
          run.osDisplayedMs != null ||
          run.visualTtfdMs != null) {
        nonWarmupWithData.add(run);
      }
    }

    final usedFallback = reliable.isEmpty && nonWarmupWithData.isNotEmpty;
    final samplePool = reliable.isNotEmpty ? reliable : nonWarmupWithData;

    final preMain = <double>[];
    final ttid = <double>[];
    final ttfd = <double>[];
    final coldTtid = <double>[];
    final coldTtfd = <double>[];
    final osTotal = <double>[];
    final osWait = <double>[];
    final osFullyDrawn = <double>[];
    final visualTtfd = <double>[];
    final spanBuckets = <String, List<double>>{};

    for (final run in samplePool) {
      final totalOs = run.osTotalTimeMs ?? run.osDisplayedMs;
      if (totalOs != null) osTotal.add(totalOs);
      if (run.osWaitTimeMs != null) osWait.add(run.osWaitTimeMs!);
      if (run.osFullyDrawnMs != null) osFullyDrawn.add(run.osFullyDrawnMs!);
      if (run.visualTtfdMs != null) visualTtfd.add(run.visualTtfdMs!);

      final inner = run.report;
      if (inner == null) continue;
      if (inner.preMainMs != null) preMain.add(inner.preMainMs!);
      if (inner.ttidMs != null) ttid.add(inner.ttidMs!);
      if (inner.ttfdMs != null) ttfd.add(inner.ttfdMs!);
      if (inner.ttidFromProcessStartMs != null) {
        coldTtid.add(inner.ttidFromProcessStartMs!);
      }
      if (inner.ttfdFromProcessStartMs != null) {
        coldTtfd.add(inner.ttfdFromProcessStartMs!);
      }

      // Match ColdStartBudget semantics: slowest completed span per name per run.
      final slowestPerSpan = <String, double>{};
      for (final span in inner.spans) {
        final duration = span.durationMs;
        if (duration == null) continue;
        final existing = slowestPerSpan[span.name];
        if (existing == null || duration > existing) {
          slowestPerSpan[span.name] = duration;
        }
      }
      for (final entry in slowestPerSpan.entries) {
        spanBuckets.putIfAbsent(entry.key, () => <double>[]).add(entry.value);
      }
    }

    final spanSummaries = <String, MetricSummary>{
      for (final entry in spanBuckets.entries)
        entry.key: MetricSummary.fromValues(entry.value)!,
    };

    final repIndex = _findRepresentativeRunIndex(samplePool);

    return ColdStartBenchmarkSummary(
      totalRuns: runs.length,
      warmupRuns: warmupRuns,
      measuredRuns: measuredRuns,
      reliableRuns: reliable.length,
      failedRuns: failedRuns,
      usedUnreliableFallback: usedFallback,
      preMainMs: MetricSummary.fromValues(preMain),
      ttidMs: MetricSummary.fromValues(ttid),
      ttfdMs: MetricSummary.fromValues(ttfd),
      ttidFromProcessStartMs: MetricSummary.fromValues(coldTtid),
      ttfdFromProcessStartMs: MetricSummary.fromValues(coldTtfd),
      osTotalTimeMs: MetricSummary.fromValues(osTotal),
      osWaitTimeMs: MetricSummary.fromValues(osWait),
      osFullyDrawnMs: MetricSummary.fromValues(osFullyDrawn),
      visualTtfdMs: MetricSummary.fromValues(visualTtfd),
      spanMs: Map<String, MetricSummary>.unmodifiable(spanSummaries),
      representativeRunIndex: repIndex,
    );
  }

  /// Representative run closest to the median, or `null` if no runs exist.
  ColdStartRunEntry? get representativeRun {
    final idx = summary.representativeRunIndex;
    if (idx == null || idx < 0 || idx >= runs.length) return null;
    return runs[idx];
  }

  int? _findRepresentativeRunIndex(List<ColdStartRunEntry> pool) {
    if (runs.isEmpty) return null;
    if (pool.isEmpty) return 0;

    final values = <double>[];
    for (final run in pool) {
      final v = run.primaryMetricMs(mode);
      if (v != null) values.add(v);
    }
    final summaryMetric = MetricSummary.fromValues(values);
    if (summaryMetric == null) {
      return runs.indexOf(pool.first);
    }

    final target = summaryMetric.p50;
    ColdStartRunEntry best = pool.first;
    var bestDelta = double.infinity;
    for (final run in pool) {
      final v = run.primaryMetricMs(mode);
      if (v == null) continue;
      final delta = (v - target).abs();
      if (delta < bestDelta) {
        bestDelta = delta;
        best = run;
      }
    }
    return runs.indexOf(best);
  }

  /// Serializes this benchmark bundle to a JSON map.
  Map<String, Object?> toJsonMap() {
    return <String, Object?>{
      'schemaVersion': schemaVersion,
      'generatedAtIso': generatedAtIso,
      'mode': mode.name,
      'requestedRuns': requestedRuns,
      'requestedWarmup': requestedWarmup,
      'environment': environment.toJsonMap(),
      'summary': summary.toJsonMap(),
      'runs': runs.map((r) => r.toJsonMap()).toList(growable: false),
    };
  }

  /// Serializes this benchmark bundle to a JSON string.
  String toJsonString({bool pretty = true}) {
    final map = toJsonMap();
    if (!pretty) return jsonEncode(map);
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert(map);
  }

  /// Parses either a [ColdStartBenchmarkReport] or a single [ColdStartReport] map.
  static ColdStartBenchmarkReport fromJsonMap(Map<String, Object?> map) {
    // Auto-detect single ColdStartReport JSON exported by ColdStartJsonExporter.
    if (!map.containsKey('runs') &&
        map.containsKey('sessionStartTimestampIso')) {
      final single = const ColdStartJsonExporter().fromJsonMap(map);
      return ColdStartBenchmarkReport.fromSingleReport(single);
    }

    final rawRuns = map['runs'];
    if (rawRuns is! List<Object?>) {
      throw const FormatException(
        'Invalid benchmark JSON: expected "runs" list or a ColdStartReport object.',
      );
    }

    final runs = <ColdStartRunEntry>[];
    for (final item in rawRuns) {
      if (item is! Map<Object?, Object?>) {
        throw const FormatException('Invalid run entry in "runs" list.');
      }
      runs.add(ColdStartRunEntry.fromJsonMap(_stringKeyedMap(item)));
    }

    final envRaw = map['environment'];
    final environment =
        envRaw is Map<Object?, Object?>
            ? ColdStartEnvironment.fromJsonMap(_stringKeyedMap(envRaw))
            : const ColdStartEnvironment();

    final schemaRaw = map['schemaVersion'];
    final reqRunsRaw = map['requestedRuns'];
    final reqWarmupRaw = map['requestedWarmup'];

    return ColdStartBenchmarkReport(
      schemaVersion:
          schemaRaw is num ? schemaRaw.toInt() : currentSchemaVersion,
      generatedAtIso:
          _optionalString(map['generatedAtIso']) ??
          DateTime.now().toUtc().toIso8601String(),
      mode: _parseMode(_optionalString(map['mode']), runs),
      environment: environment,
      requestedRuns:
          reqRunsRaw is num
              ? reqRunsRaw.toInt()
              : runs.where((r) => !r.isWarmup).length,
      requestedWarmup:
          reqWarmupRaw is num
              ? reqWarmupRaw.toInt()
              : runs.where((r) => r.isWarmup).length,
      runs: List<ColdStartRunEntry>.unmodifiable(runs),
    );
  }

  /// Parses either a benchmark JSON string or a single [ColdStartReport] JSON string.
  static ColdStartBenchmarkReport fromJsonString(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<Object?, Object?>) {
      throw const FormatException(
        'Expected a JSON object for cold start report.',
      );
    }
    return fromJsonMap(_stringKeyedMap(decoded));
  }
}

/// Direction of a metric change compared to a baseline.
enum DiffTrend {
  /// Current launch time is faster than baseline.
  improved,

  /// Current launch time is slower than baseline.
  regressed,

  /// Change is within noise tolerance.
  neutral,
}

/// Comparison of one metric against a baseline report.
final class MetricDiff {
  /// Creates a metric diff.
  const MetricDiff({
    required this.metricKey,
    required this.label,
    required this.baselineMs,
    required this.currentMs,
    required this.deltaMs,
    required this.deltaPercent,
    required this.trend,
  });

  /// Canonical key (e.g. `ttidFromProcessStartMs` or span name).
  final String metricKey;

  /// Human-readable label.
  final String label;

  /// Baseline value in ms.
  final double baselineMs;

  /// Current value in ms.
  final double currentMs;

  /// `currentMs - baselineMs` (negative is faster/better).
  final double deltaMs;

  /// Relative change in percent (`null` when baseline was 0).
  final double? deltaPercent;

  /// Categorized trend direction.
  final DiffTrend trend;

  /// Builds a [MetricDiff] with noise thresholds to avoid flagging tiny jitter.
  static MetricDiff compute({
    required String metricKey,
    required String label,
    required double baselineMs,
    required double currentMs,
    double noiseFloorMs = 5.0,
    double noiseFloorPercent = 2.0,
  }) {
    final deltaMs = currentMs - baselineMs;
    final double? deltaPct =
        baselineMs.abs() < 0.001 ? null : (deltaMs / baselineMs) * 100.0;

    final isWithinNoise =
        deltaMs.abs() < noiseFloorMs ||
        (deltaPct != null && deltaPct.abs() < noiseFloorPercent);
    final trend =
        isWithinNoise
            ? DiffTrend.neutral
            : (deltaMs < 0 ? DiffTrend.improved : DiffTrend.regressed);

    return MetricDiff(
      metricKey: metricKey,
      label: label,
      baselineMs: baselineMs,
      currentMs: currentMs,
      deltaMs: deltaMs,
      deltaPercent: deltaPct,
      trend: trend,
    );
  }

  /// Serializes this diff to a JSON map.
  Map<String, Object?> toJsonMap() {
    return <String, Object?>{
      'metricKey': metricKey,
      'label': label,
      'baselineMs': _roundMs(baselineMs),
      'currentMs': _roundMs(currentMs),
      'deltaMs': _roundMs(deltaMs),
      if (deltaPercent != null) 'deltaPercent': _roundMs(deltaPercent!),
      'trend': trend.name,
    };
  }
}

/// Comparison between a current benchmark and a previous baseline benchmark.
final class ColdStartBaselineDiff {
  /// Creates a baseline comparison result.
  const ColdStartBaselineDiff({
    required this.stat,
    required this.baselineGeneratedAtIso,
    required this.baselineEnvironment,
    required this.metrics,
    required this.spanDiffs,
  });

  /// Aggregate statistic compared (e.g. P50).
  final ColdStartMetricStat stat;

  /// Timestamp of the baseline report.
  final String baselineGeneratedAtIso;

  /// Environment metadata from the baseline report.
  final ColdStartEnvironment baselineEnvironment;

  /// Top-level metric diffs keyed by canonical metric key.
  final Map<String, MetricDiff> metrics;

  /// Per-span diffs keyed by span name.
  final Map<String, MetricDiff> spanDiffs;

  static const List<(String, String)> _topLevelMetrics = <(String, String)>[
    ('ttfdFromProcessStartMs', 'Cold TTFD'),
    ('ttidFromProcessStartMs', 'Cold TTID'),
    ('preMainMs', 'Pre-main'),
    ('ttidMs', 'TTID'),
    ('ttfdMs', 'TTFD'),
    ('osTotalTimeMs', 'TTID (OS)'),
    ('visualTtfdMs', 'TTFD (Visual)'),
    ('osFullyDrawnMs', 'TTFD (OS)'),
    ('osWaitTimeMs', 'OS WaitTime'),
  ];

  /// Compares [current] against [baseline] using [stat].
  static ColdStartBaselineDiff compare({
    required ColdStartBenchmarkReport current,
    required ColdStartBenchmarkReport baseline,
    ColdStartMetricStat stat = ColdStartMetricStat.p50,
  }) {
    final currSummary = current.summary;
    final baseSummary = baseline.summary;
    final metrics = <String, MetricDiff>{};

    for (final (key, label) in _topLevelMetrics) {
      final currVal = currSummary.metricByKey(key)?.valueFor(stat);
      final baseVal = baseSummary.metricByKey(key)?.valueFor(stat);
      if (currVal != null && baseVal != null) {
        metrics[key] = MetricDiff.compute(
          metricKey: key,
          label: label,
          baselineMs: baseVal,
          currentMs: currVal,
        );
      }
    }

    final spanDiffs = <String, MetricDiff>{};
    for (final entry in currSummary.spanMs.entries) {
      final baseSpan = baseSummary.spanMs[entry.key];
      if (baseSpan == null) continue;
      spanDiffs[entry.key] = MetricDiff.compute(
        metricKey: entry.key,
        label: entry.key,
        baselineMs: baseSpan.valueFor(stat),
        currentMs: entry.value.valueFor(stat),
      );
    }

    return ColdStartBaselineDiff(
      stat: stat,
      baselineGeneratedAtIso: baseline.generatedAtIso,
      baselineEnvironment: baseline.environment,
      metrics: Map<String, MetricDiff>.unmodifiable(metrics),
      spanDiffs: Map<String, MetricDiff>.unmodifiable(spanDiffs),
    );
  }

  /// Serializes this diff to a JSON map.
  Map<String, Object?> toJsonMap() {
    return <String, Object?>{
      'stat': stat.name,
      'baselineGeneratedAtIso': baselineGeneratedAtIso,
      'baselineEnvironment': baselineEnvironment.toJsonMap(),
      'metrics': <String, Object?>{
        for (final entry in metrics.entries) entry.key: entry.value.toJsonMap(),
      },
      'spanDiffs': <String, Object?>{
        for (final entry in spanDiffs.entries)
          entry.key: entry.value.toJsonMap(),
      },
    };
  }
}

/// Evaluation outcome of one CI budget rule.
final class ColdStartBudgetCheck {
  /// Creates a budget check result.
  const ColdStartBudgetCheck({
    required this.metricKey,
    required this.label,
    required this.budgetMs,
    required this.actualMs,
    required this.passed,
    this.spanName,
  });

  /// Metric key (`preMainMs`, `ttidMs`, `osTotalTimeMs`, `span`, etc.).
  final String metricKey;

  /// Human-readable metric or span name.
  final String label;

  /// Configured ceiling in ms.
  final double budgetMs;

  /// Measured statistic in ms, or `null` when not recorded.
  final double? actualMs;

  /// Whether [actualMs] was recorded and `<= budgetMs`.
  final bool passed;

  /// Span name if this rule targets an individual span.
  final String? spanName;

  /// Whether the budgeted metric was missing.
  bool get isMissing => actualMs == null;

  /// Formats a human-readable line matching `ColdStartBudgetViolation`.
  String formatLine() {
    final actual = actualMs;
    final measured =
        actual == null ? 'not recorded' : '${actual.toStringAsFixed(1)} ms';
    final status = passed ? 'PASS' : 'FAIL';
    return '[$status] $label: $measured (budget ${budgetMs.toStringAsFixed(1)} ms)';
  }

  /// Serializes this check to a JSON map.
  Map<String, Object?> toJsonMap() {
    return <String, Object?>{
      'metricKey': metricKey,
      'label': label,
      'budgetMs': _roundMs(budgetMs),
      if (actualMs != null) 'actualMs': _roundMs(actualMs!),
      'passed': passed,
      'isMissing': isMissing,
      if (spanName != null) 'spanName': spanName,
    };
  }
}

/// Result of evaluating a [ColdStartBenchmarkBudget] against a benchmark report.
final class ColdStartBenchmarkBudgetResult {
  /// Creates a budget evaluation result.
  const ColdStartBenchmarkBudgetResult({
    required this.stat,
    required this.checks,
  });

  /// Statistic evaluated (e.g. P50, P90, max).
  final ColdStartMetricStat stat;

  /// Outcome of every configured rule.
  final List<ColdStartBudgetCheck> checks;

  /// Whether every configured rule passed.
  bool get passed => checks.every((c) => c.passed);

  /// Only the rules that failed.
  List<ColdStartBudgetCheck> get violations =>
      checks.where((c) => !c.passed).toList(growable: false);

  /// Serializes this result to a JSON map.
  Map<String, Object?> toJsonMap() {
    return <String, Object?>{
      'stat': stat.name,
      'passed': passed,
      'checks': checks.map((c) => c.toJsonMap()).toList(growable: false),
    };
  }
}

/// Performance budget for CLI and CI regression gates (supports full & basic modes).
final class ColdStartBenchmarkBudget {
  /// Creates a benchmark budget.
  const ColdStartBenchmarkBudget({
    this.stat = ColdStartMetricStat.p50,
    this.preMainMs,
    this.ttidMs,
    this.ttfdMs,
    this.ttidFromProcessStartMs,
    this.ttfdFromProcessStartMs,
    this.osTotalTimeMs,
    this.spanMs = const <String, double>{},
  });

  /// Aggregate statistic checked when multiple runs exist.
  final ColdStartMetricStat stat;

  /// Limit for `preMainMs`.
  final double? preMainMs;

  /// Limit for `ttidMs`.
  final double? ttidMs;

  /// Limit for `ttfdMs`.
  final double? ttfdMs;

  /// Limit for `ttidFromProcessStartMs`.
  final double? ttidFromProcessStartMs;

  /// Limit for `ttfdFromProcessStartMs`.
  final double? ttfdFromProcessStartMs;

  /// Limit for Android OS `TotalTime` (useful in basic mode too).
  final double? osTotalTimeMs;

  /// Per-span duration limits keyed by span name.
  final Map<String, double> spanMs;

  /// Whether no limits are configured.
  bool get isEmpty =>
      preMainMs == null &&
      ttidMs == null &&
      ttfdMs == null &&
      ttidFromProcessStartMs == null &&
      ttfdFromProcessStartMs == null &&
      osTotalTimeMs == null &&
      spanMs.isEmpty;

  /// Merges [overrides] on top of this budget (non-null override fields win).
  ColdStartBenchmarkBudget mergeWith(
    ColdStartBenchmarkBudget overrides, {
    bool overrideStat = false,
  }) {
    return ColdStartBenchmarkBudget(
      stat: overrideStat ? overrides.stat : stat,
      preMainMs: overrides.preMainMs ?? preMainMs,
      ttidMs: overrides.ttidMs ?? ttidMs,
      ttfdMs: overrides.ttfdMs ?? ttfdMs,
      ttidFromProcessStartMs:
          overrides.ttidFromProcessStartMs ?? ttidFromProcessStartMs,
      ttfdFromProcessStartMs:
          overrides.ttfdFromProcessStartMs ?? ttfdFromProcessStartMs,
      osTotalTimeMs: overrides.osTotalTimeMs ?? osTotalTimeMs,
      spanMs: Map<String, double>.unmodifiable(<String, double>{
        ...spanMs,
        ...overrides.spanMs,
      }),
    );
  }

  /// Evaluates all configured limits against [report].
  ColdStartBenchmarkBudgetResult evaluate(ColdStartBenchmarkReport report) {
    final summary = report.summary;
    final checks = <ColdStartBudgetCheck>[];

    void checkMetric(
      String key,
      String label,
      double? limit,
      MetricSummary? metric,
    ) {
      if (limit == null) return;
      final actual = metric?.valueFor(stat);
      checks.add(
        ColdStartBudgetCheck(
          metricKey: key,
          label: label,
          budgetMs: limit,
          actualMs: actual,
          passed: actual != null && actual <= limit,
        ),
      );
    }

    checkMetric('preMainMs', 'Pre-main', preMainMs, summary.preMainMs);
    checkMetric('ttidMs', 'TTID', ttidMs, summary.ttidMs);
    checkMetric('ttfdMs', 'TTFD', ttfdMs, summary.ttfdMs);
    checkMetric(
      'ttidFromProcessStartMs',
      'Cold TTID',
      ttidFromProcessStartMs,
      summary.ttidFromProcessStartMs,
    );
    checkMetric(
      'ttfdFromProcessStartMs',
      'Cold TTFD',
      ttfdFromProcessStartMs,
      summary.ttfdFromProcessStartMs,
    );
    checkMetric(
      'osTotalTimeMs',
      'OS TotalTime',
      osTotalTimeMs,
      summary.osTotalTimeMs,
    );

    for (final entry in spanMs.entries) {
      final actual = summary.spanMs[entry.key]?.valueFor(stat);
      checks.add(
        ColdStartBudgetCheck(
          metricKey: 'span',
          label: entry.key,
          budgetMs: entry.value,
          actualMs: actual,
          passed: actual != null && actual <= entry.value,
          spanName: entry.key,
        ),
      );
    }

    return ColdStartBenchmarkBudgetResult(
      stat: stat,
      checks: List<ColdStartBudgetCheck>.unmodifiable(checks),
    );
  }

  /// Parses a budget from a JSON map.
  static ColdStartBenchmarkBudget fromJsonMap(Map<String, Object?> map) {
    final statRaw = _optionalString(map['stat']);
    final stat =
        statRaw == null ? ColdStartMetricStat.p50 : parseMetricStat(statRaw);

    final rawSpans = map['spanMs'];
    final spanMs = <String, double>{};
    if (rawSpans is Map<Object?, Object?>) {
      for (final entry in rawSpans.entries) {
        final key = entry.key;
        final val = _optionalDouble(entry.value);
        if (key is String && key.trim().isNotEmpty && val != null) {
          spanMs[key.trim()] = val;
        }
      }
    } else if (rawSpans != null) {
      throw const FormatException('Budget "spanMs" must be a JSON object.');
    }

    return ColdStartBenchmarkBudget(
      stat: stat,
      preMainMs: _optionalDouble(map['preMainMs']),
      ttidMs: _optionalDouble(map['ttidMs']),
      ttfdMs: _optionalDouble(map['ttfdMs']),
      ttidFromProcessStartMs: _optionalDouble(map['ttidFromProcessStartMs']),
      ttfdFromProcessStartMs: _optionalDouble(map['ttfdFromProcessStartMs']),
      osTotalTimeMs: _optionalDouble(map['osTotalTimeMs']),
      spanMs: Map<String, double>.unmodifiable(spanMs),
    );
  }

  /// Parses a budget from a JSON string.
  static ColdStartBenchmarkBudget fromJsonString(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<Object?, Object?>) {
      throw const FormatException('Expected a JSON object for budget file.');
    }
    return fromJsonMap(_stringKeyedMap(decoded));
  }
}

/// Parses a [ColdStartMetricStat] by name (case-insensitive).
ColdStartMetricStat parseMetricStat(String raw) {
  final normalized = raw.trim().toLowerCase();
  for (final value in ColdStartMetricStat.values) {
    if (value.name == normalized) return value;
  }
  throw FormatException(
    'Unknown stat "$raw". Expected one of: '
    '${ColdStartMetricStat.values.map((v) => v.name).join(', ')}.',
  );
}

double _roundMs(double value) => (value * 100).roundToDouble() / 100.0;

Map<String, Object?> _stringKeyedMap(Map<Object?, Object?> raw) {
  return <String, Object?>{
    for (final entry in raw.entries)
      if (entry.key is String) entry.key! as String: entry.value,
  };
}

String? _optionalString(Object? value) {
  if (value is String && value.isNotEmpty) return value;
  return null;
}

double? _optionalDouble(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  throw FormatException('Expected numeric value, got $value.');
}

ColdStartBuildMode _parseBuildMode(String? raw) {
  if (raw == null) return ColdStartBuildMode.unknown;
  for (final value in ColdStartBuildMode.values) {
    if (value.name == raw.toLowerCase()) return value;
  }
  return ColdStartBuildMode.unknown;
}

ColdStartBenchmarkMode _parseMode(String? raw, List<ColdStartRunEntry> runs) {
  if (raw != null) {
    for (final value in ColdStartBenchmarkMode.values) {
      if (value.name == raw.toLowerCase()) return value;
    }
  }
  final hasAnyTracerReport = runs.any((r) => r.report != null);
  return hasAnyTracerReport
      ? ColdStartBenchmarkMode.full
      : ColdStartBenchmarkMode.basic;
}
