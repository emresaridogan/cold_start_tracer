import '../export/cold_start_benchmark_report.dart';
import '../export/cold_start_comparison_report.dart';
import 'android_adb.dart';
import 'benchmark_executor.dart';
import 'cli_args.dart';
import 'screen_recording_analyzer.dart';

/// Descriptor for one side (`before` or `after`) of an Android A/B comparison.
final class CompareTarget {
  /// Creates a comparison target.
  const CompareTarget({
    required this.label,
    required this.packageName,
    required this.componentName,
    required this.environment,
    this.apkPath,
  });

  /// Display label (e.g. `Store`, `New build`).
  final String label;

  /// Android package name (`applicationId`).
  final String packageName;

  /// Launch component (`package/activity`).
  final String componentName;

  /// Environment metadata for this variant.
  final ColdStartEnvironment environment;

  /// Optional APK path; required when switching between two APKs sharing [packageName].
  final String? apkPath;
}

/// Callback invoked after each launch during Before-vs-After comparison.
typedef CompareProgressCallback =
    void Function({
      required bool isAfter,
      required String label,
      required ColdStartRunEntry entry,
      required ColdStartBenchmarkMode mode,
      required int completedLaunches,
      required int totalPlannedLaunches,
    });

/// Callback invoked when switching APKs on-device.
typedef CompareSwitchCallback = void Function(String message);

/// Executes a sequential Before-then-After comparison on Android.
final class CompareExecutor {
  /// Creates a comparison executor.
  CompareExecutor({
    required this.adb,
    ScreenRecordingAnalyzer? screenAnalyzer,
    Duration settleDelay = const Duration(milliseconds: 500),
    Duration basicDetectGrace = const Duration(milliseconds: 3000),
    Duration preRecordDelay = const Duration(milliseconds: 350),
    Duration postRecordBuffer = const Duration(milliseconds: 1200),
  }) : _benchmarkExecutor = BenchmarkExecutor(
         adb: adb,
         screenAnalyzer: screenAnalyzer,
         settleDelay: settleDelay,
         basicDetectGrace: basicDetectGrace,
         preRecordDelay: preRecordDelay,
         postRecordBuffer: postRecordBuffer,
       );

  /// ADB client.
  final AdbClient adb;
  final BenchmarkExecutor _benchmarkExecutor;
  bool _cancelled = false;

  /// Cancels any active recording or logcat session.
  Future<void> cancel() async {
    _cancelled = true;
    await _benchmarkExecutor.cancel();
  }

  /// Runs all [beforeTarget] launches (warmup + measured) first, then switches
  /// to [afterTarget] and runs all its launches (warmup + measured).
  Future<ColdStartComparisonReport> execute({
    required String deviceId,
    required CompareTarget beforeTarget,
    required CompareTarget afterTarget,
    required CliRunMode requestedMode,
    required CliWaitFor waitFor,
    required int runsPerVariant,
    required int warmupPerVariant,
    required Duration ttfdTimeout,
    required Duration timeout,
    required bool clearData,
    required bool captureFilmstrip,
    required double recordSeconds,
    required double frameIntervalSeconds,
    String? title,
    String? subtitle,
    CompareProgressCallback? onRunCompleted,
    CompareSwitchCallback? onStatus,
  }) async {
    final samePackage = beforeTarget.packageName == afterTarget.packageName;
    if (samePackage &&
        (beforeTarget.apkPath == null || afterTarget.apkPath == null)) {
      throw const AdbException(
        'Both variants share the same Android package name '
        'but do not have APK paths for switching.',
      );
    }

    // If packages differ, install any provided APKs once upfront.
    if (!samePackage) {
      if (beforeTarget.apkPath != null) {
        onStatus?.call('Installing ${beforeTarget.label} APK...');
        await adb.installApk(
          deviceId,
          beforeTarget.apkPath!,
          packageName: beforeTarget.packageName,
          uninstallOnConflict: true,
        );
      }
      if (afterTarget.apkPath != null) {
        onStatus?.call('Installing ${afterTarget.label} APK...');
        await adb.installApk(
          deviceId,
          afterTarget.apkPath!,
          packageName: afterTarget.packageName,
          uninstallOnConflict: true,
        );
      }
    }

    String? installedSide;
    Future<void> ensureInstalled(bool isAfter) async {
      if (!samePackage) return;
      final sideKey = isAfter ? 'after' : 'before';
      if (installedSide == sideKey) return;
      final target = isAfter ? afterTarget : beforeTarget;
      onStatus?.call(
        'Switching package ${target.packageName} → ${target.label} '
        '(uninstall + install)...',
      );
      await adb.uninstallPackage(deviceId, target.packageName);
      await adb.installApk(
        deviceId,
        target.apkPath!,
        packageName: target.packageName,
        uninstallOnConflict: true,
      );
      installedSide = sideKey;
    }

    final beforeEntries = <ColdStartRunEntry>[];
    final afterEntries = <ColdStartRunEntry>[];
    ColdStartBenchmarkMode? beforeMode = switch (requestedMode) {
      CliRunMode.full => ColdStartBenchmarkMode.full,
      CliRunMode.basic => ColdStartBenchmarkMode.basic,
      CliRunMode.auto => null,
    };
    ColdStartBenchmarkMode? afterMode = beforeMode;

    final totalPlanned = (warmupPerVariant + runsPerVariant) * 2;
    var completed = 0;

    Future<void> launchVariant({
      required bool isAfter,
      required int index,
      required bool isWarmup,
    }) async {
      if (_cancelled) return;
      await ensureInstalled(isAfter);
      final target = isAfter ? afterTarget : beforeTarget;
      final locked = isAfter ? afterMode : beforeMode;

      final outcome = await _benchmarkExecutor.executeSingleLaunch(
        deviceId: deviceId,
        packageName: target.packageName,
        componentName: target.componentName,
        index: index,
        isWarmup: isWarmup,
        requestedMode: requestedMode,
        lockedMode: locked,
        waitFor: waitFor,
        ttfdTimeout: ttfdTimeout,
        timeout: timeout,
        clearData: clearData,
        captureFilmstrip: captureFilmstrip && !isWarmup,
        recordSeconds: recordSeconds,
        frameIntervalSeconds: frameIntervalSeconds,
      );

      if (isAfter) {
        if (afterMode == null && outcome.detectedMode != null) {
          afterMode = outcome.detectedMode;
        }
        afterEntries.add(outcome.entry);
      } else {
        if (beforeMode == null && outcome.detectedMode != null) {
          beforeMode = outcome.detectedMode;
        }
        beforeEntries.add(outcome.entry);
      }

      completed++;
      onRunCompleted?.call(
        isAfter: isAfter,
        label: target.label,
        entry: outcome.entry,
        mode:
            (isAfter ? afterMode : beforeMode) ??
            outcome.detectedMode ??
            ColdStartBenchmarkMode.basic,
        completedLaunches: completed,
        totalPlannedLaunches: totalPlanned,
      );
    }

    // Phase 1: complete all Before runs (warmup + measured) first.
    for (var w = 1; w <= warmupPerVariant; w++) {
      if (_cancelled) break;
      await launchVariant(isAfter: false, index: w, isWarmup: true);
    }
    for (var r = 1; r <= runsPerVariant; r++) {
      if (_cancelled) break;
      await launchVariant(isAfter: false, index: r, isWarmup: false);
    }

    // Phase 2: switch once and complete all After runs (warmup + measured).
    for (var w = 1; w <= warmupPerVariant; w++) {
      if (_cancelled) break;
      await launchVariant(isAfter: true, index: w, isWarmup: true);
    }
    for (var r = 1; r <= runsPerVariant; r++) {
      if (_cancelled) break;
      await launchVariant(isAfter: true, index: r, isWarmup: false);
    }

    final nowIso = DateTime.now().toUtc().toIso8601String();
    final beforeBench = ColdStartBenchmarkReport(
      generatedAtIso: nowIso,
      mode:
          beforeMode ??
          (beforeEntries.any((e) => e.report != null)
              ? ColdStartBenchmarkMode.full
              : ColdStartBenchmarkMode.basic),
      environment: beforeTarget.environment,
      requestedRuns: runsPerVariant,
      requestedWarmup: warmupPerVariant,
      runs: List<ColdStartRunEntry>.unmodifiable(beforeEntries),
    );
    final afterBench = ColdStartBenchmarkReport(
      generatedAtIso: nowIso,
      mode:
          afterMode ??
          (afterEntries.any((e) => e.report != null)
              ? ColdStartBenchmarkMode.full
              : ColdStartBenchmarkMode.basic),
      environment: afterTarget.environment,
      requestedRuns: runsPerVariant,
      requestedWarmup: warmupPerVariant,
      runs: List<ColdStartRunEntry>.unmodifiable(afterEntries),
    );

    return ColdStartComparisonReport(
      generatedAtIso: nowIso,
      title: title,
      subtitle: subtitle,
      beforeLabel: beforeTarget.label,
      afterLabel: afterTarget.label,
      schedule: ComparisonSchedule.sequential,
      frameIntervalSeconds: frameIntervalSeconds,
      recordSeconds: recordSeconds,
      before: beforeBench,
      after: afterBench,
    );
  }
}
