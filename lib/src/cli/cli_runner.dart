import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../export/cold_start_benchmark_report.dart';
import '../export/cold_start_comparison_html_exporter.dart';
import '../export/cold_start_comparison_report.dart';
import '../export/cold_start_html_exporter.dart';
import 'android_adb.dart';
import 'android_project.dart';
import 'benchmark_executor.dart';
import 'budget_loader.dart';
import 'cli_args.dart';
import 'compare_executor.dart';
import 'screen_recording_analyzer.dart';

/// Function that opens a generated HTML file in the user's default browser.
typedef BrowserOpener = Future<bool> Function(String filePath);

/// Main orchestrator for the `cold_start_tracer` CLI.
final class CliRunner {
  /// Creates a CLI runner with injectable I/O and platform hooks for testing.
  CliRunner({
    AdbClient? adbClient,
    ScreenRecordingAnalyzer? screenAnalyzer,
    StringSink? out,
    StringSink? err,
    BrowserOpener? browserOpener,
    Map<String, String>? environment,
    Duration settleDelay = const Duration(milliseconds: 500),
    Duration basicDetectGrace = const Duration(milliseconds: 3000),
    Duration preRecordDelay = const Duration(milliseconds: 350),
    Duration postRecordBuffer = const Duration(milliseconds: 1200),
  }) : _adbClient = adbClient,
       _screenAnalyzer = screenAnalyzer,
       _out = out ?? stdout,
       _err = err ?? stderr,
       _browserOpener = browserOpener ?? _defaultOpenBrowser,
       _environment = environment ?? Platform.environment,
       _settleDelay = settleDelay,
       _basicDetectGrace = basicDetectGrace,
       _preRecordDelay = preRecordDelay,
       _postRecordBuffer = postRecordBuffer;

  final AdbClient? _adbClient;
  final ScreenRecordingAnalyzer? _screenAnalyzer;
  final StringSink _out;
  final StringSink _err;
  final BrowserOpener _browserOpener;
  final Map<String, String> _environment;
  final Duration _settleDelay;
  final Duration _basicDetectGrace;
  final Duration _preRecordDelay;
  final Duration _postRecordBuffer;

  BenchmarkExecutor? _activeExecutor;
  CompareExecutor? _activeCompareExecutor;

  /// Cancels any active benchmark or comparison execution (used on SIGINT).
  Future<void> cancel() async {
    await _activeExecutor?.cancel();
    await _activeCompareExecutor?.cancel();
  }

  /// Executes [args] and returns a standard process exit code:
  /// - `0`: success (and all budgets passed)
  /// - `1`: CI budget violation (reports are still written)
  /// - `2`: usage, device, build, or runtime error
  Future<int> run(List<String> args) async {
    final CliOptions options;
    try {
      options = CliArgParser.parse(args);
    } on CliUsageException catch (e) {
      _err.writeln('Error: ${e.message}');
      _err.writeln('Run with --help for usage.');
      return 2;
    }

    switch (options.command) {
      case CliCommand.help:
        _out.write(CliArgParser.usageText);
        return 0;
      case CliCommand.version:
        _out.writeln('cold_start_tracer ${CliArgParser.packageVersion}');
        return 0;
      case CliCommand.report:
        return _runReportCommand(options);
      case CliCommand.compare:
        return _runCompareCommand(options);
      case CliCommand.run:
        return _runBenchmarkCommand(options);
    }
  }

  Future<int> _runReportCommand(CliOptions options) async {
    try {
      final inputPath = options.inputPath!;
      final inputFile = File(inputPath);
      if (!inputFile.existsSync()) {
        _err.writeln('Error: Input JSON file not found: $inputPath');
        return 2;
      }

      final rawJson = inputFile.readAsStringSync();
      final decoded = jsonDecode(rawJson);
      if (decoded is Map<Object?, Object?> &&
          (decoded['kind'] == 'comparison' ||
              (decoded.containsKey('before') &&
                  decoded.containsKey('after')))) {
        final comparison = ColdStartComparisonReport.fromJsonString(rawJson);
        final updated = ColdStartComparisonReport(
          generatedAtIso: comparison.generatedAtIso,
          before: comparison.before,
          after: comparison.after,
          title: options.title ?? comparison.title,
          subtitle: options.subtitle ?? comparison.subtitle,
          beforeLabel: options.beforeLabel ?? comparison.beforeLabel,
          afterLabel: options.afterLabel ?? comparison.afterLabel,
          schedule: comparison.schedule,
          frameIntervalSeconds: comparison.frameIntervalSeconds,
          recordSeconds: comparison.recordSeconds,
        );
        return await _finalizeAndRenderComparison(
          options: options,
          comparison: updated,
          writeJsonFile: false,
        );
      }

      final benchmark = ColdStartBenchmarkReport.fromJsonString(rawJson);
      return await _finalizeAndRender(
        options: options,
        benchmark: benchmark,
        writeJsonFile: false,
      );
    } on CliUsageException catch (e) {
      _err.writeln('Error: ${e.message}');
      return 2;
    } on FormatException catch (e) {
      _err.writeln('Error: Failed to parse JSON report: ${e.message}');
      return 2;
    } on FileSystemException catch (e) {
      _err.writeln('Error: File I/O failed: ${e.message}');
      return 2;
    }
  }

  Future<int> _runCompareCommand(CliOptions options) async {
    try {
      // 1. Offline comparison from two saved JSON files.
      if (options.inputPath != null && options.secondInputPath != null) {
        final beforeFile = File(options.inputPath!);
        final afterFile = File(options.secondInputPath!);
        if (!beforeFile.existsSync()) {
          _err.writeln('Error: Before JSON file not found: ${beforeFile.path}');
          return 2;
        }
        if (!afterFile.existsSync()) {
          _err.writeln('Error: After JSON file not found: ${afterFile.path}');
          return 2;
        }

        final beforeBench = ColdStartBenchmarkReport.fromJsonString(
          beforeFile.readAsStringSync(),
        );
        final afterBench = ColdStartBenchmarkReport.fromJsonString(
          afterFile.readAsStringSync(),
        );
        final defaultBeforeLabel =
            options.language == ComparisonLanguage.tr ? 'Önce' : 'Before';
        final defaultAfterLabel =
            options.language == ComparisonLanguage.tr ? 'Sonra' : 'After';

        final comparison = ColdStartComparisonReport(
          generatedAtIso: DateTime.now().toUtc().toIso8601String(),
          before: beforeBench,
          after: afterBench,
          title: options.title,
          subtitle: options.subtitle,
          beforeLabel: options.beforeLabel ?? defaultBeforeLabel,
          afterLabel: options.afterLabel ?? defaultAfterLabel,
          schedule: ComparisonSchedule.offline,
          frameIntervalSeconds: options.frameIntervalSeconds,
          recordSeconds: options.recordSeconds,
        );

        return await _finalizeAndRenderComparison(
          options: options,
          comparison: comparison,
          writeJsonFile: options.jsonOutputPath != null,
        );
      }

      // 2. Live Android sequential comparison (two APKs or two installed packages).
      _validateOptionalInputFiles(options);
      final adb = _adbClient ?? ProcessAdbClient();
      final projectDir = options.projectDir ?? Directory.current.path;
      final projectTools = AndroidProjectTools(
        projectDir: projectDir,
        verbose: options.verbose,
      );

      final device = await _selectDevice(adb, options.deviceId);
      _out.writeln(
        'Device: ${device.serial}'
        '${device.model == null ? '' : ' (${device.model})'}',
      );

      final defaultBeforeLabel =
          options.language == ComparisonLanguage.tr ? 'Önce' : 'Before';
      final defaultAfterLabel =
          options.language == ComparisonLanguage.tr ? 'Sonra' : 'After';
      final beforeLabel = options.beforeLabel ?? defaultBeforeLabel;
      final afterLabel = options.afterLabel ?? defaultAfterLabel;

      final beforeApk = options.beforeApkPath;
      String? afterApk = options.afterApkPath;
      var builtAfter = false;

      if (beforeApk != null && !File(beforeApk).existsSync()) {
        _err.writeln('Error: Before APK not found: $beforeApk');
        return 2;
      }
      if (afterApk != null && !File(afterApk).existsSync()) {
        _err.writeln('Error: After APK not found: $afterApk');
        return 2;
      }

      // If user passed --before <apk> without --after, build current project automatically.
      if (beforeApk != null &&
          afterApk == null &&
          options.afterPackageName == null) {
        final injectDefine = options.runMode != CliRunMode.basic;
        _out.writeln(
          'Building After APK (${options.buildMode.name}) from project...',
        );
        afterApk = await projectTools.buildApk(
          buildMode: options.buildMode,
          flavor: options.flavor,
          target: options.target,
          dartDefines: options.dartDefines,
          injectCliDefine: injectDefine,
          onLog: (line) => _out.writeln('  $line'),
        );
        builtAfter = true;
        _out.writeln('Built After APK: $afterApk');
      }

      final beforeApkId =
          beforeApk != null
              ? await projectTools.inspectApk(beforeApk)
              : const AndroidAppIdentity();
      final afterApkId =
          afterApk != null
              ? await projectTools.inspectApk(afterApk)
              : const AndroidAppIdentity();
      final gradleId = projectTools.inspectGradleProject(
        flavor: options.flavor,
      );

      final beforePkg =
          options.beforePackageName ??
          beforeApkId.packageName ??
          options.packageName ??
          gradleId.packageName;
      final afterPkg =
          options.afterPackageName ??
          afterApkId.packageName ??
          options.packageName ??
          beforePkg ??
          gradleId.packageName;

      if (beforePkg == null || beforePkg.isEmpty) {
        _err.writeln(
          'Error: Could not determine Before package name. '
          'Pass --before-package <com.example.app> explicitly.',
        );
        return 2;
      }
      if (afterPkg == null || afterPkg.isEmpty) {
        _err.writeln(
          'Error: Could not determine After package name. '
          'Pass --after-package <com.example.app> explicitly.',
        );
        return 2;
      }

      Future<String> resolveComponent({
        required String pkg,
        String? explicitActivity,
        AndroidAppIdentity apkId = const AndroidAppIdentity(),
        String? fallbackGradleActivity,
      }) async {
        if (explicitActivity != null && explicitActivity.isNotEmpty) {
          return explicitActivity.contains('/')
              ? explicitActivity
              : '$pkg/$explicitActivity';
        }
        if (apkId.componentName != null) return apkId.componentName!;
        final onDevice = await adb.resolveLauncherActivity(device.serial, pkg);
        if (onDevice != null) return onDevice;
        if (fallbackGradleActivity != null &&
            fallbackGradleActivity.isNotEmpty) {
          return fallbackGradleActivity.contains('/')
              ? fallbackGradleActivity
              : '$pkg/$fallbackGradleActivity';
        }
        return '$pkg/.MainActivity';
      }

      final beforeComp = await resolveComponent(
        pkg: beforePkg,
        explicitActivity: options.beforeActivityName ?? options.activityName,
        apkId: beforeApkId,
        fallbackGradleActivity: gradleId.activityName,
      );
      final afterComp = await resolveComponent(
        pkg: afterPkg,
        explicitActivity: options.afterActivityName ?? options.activityName,
        apkId: afterApkId,
        fallbackGradleActivity: gradleId.activityName,
      );

      final git = await projectTools.readGitMetadata();
      final beforeEnv = await adb.readDeviceEnvironment(
        device.serial,
        buildMode:
            beforeApk != null ? options.buildMode : ColdStartBuildMode.unknown,
        packageName: beforePkg,
        activityName: beforeComp,
      );
      final afterEnv = await adb.readDeviceEnvironment(
        device.serial,
        buildMode:
            (builtAfter || afterApk != null)
                ? options.buildMode
                : ColdStartBuildMode.unknown,
        packageName: afterPkg,
        activityName: afterComp,
        gitBranch: git.branch,
        gitCommit: git.commit,
        gitDirty: git.isDirty,
      );

      final captureFilmstrip = options.filmstrip ?? true;
      _out.writeln(
        'Comparing "$beforeLabel" ($beforePkg) vs "$afterLabel" ($afterPkg) '
        '— ${options.runs} run${options.runs == 1 ? '' : 's'}/build (Before → After)'
        '${captureFilmstrip ? ', filmstrip ${options.recordSeconds.toStringAsFixed(0)}s @ ${options.frameIntervalSeconds}s' : ''}...',
      );

      final executor = CompareExecutor(
        adb: adb,
        screenAnalyzer: _screenAnalyzer,
        settleDelay: _settleDelay,
        basicDetectGrace: _basicDetectGrace,
        preRecordDelay: _preRecordDelay,
        postRecordBuffer: _postRecordBuffer,
      );
      _activeCompareExecutor = executor;

      final comparison = await executor.execute(
        deviceId: device.serial,
        beforeTarget: CompareTarget(
          label: beforeLabel,
          packageName: beforePkg,
          componentName: beforeComp,
          environment: beforeEnv,
          apkPath: beforeApk,
        ),
        afterTarget: CompareTarget(
          label: afterLabel,
          packageName: afterPkg,
          componentName: afterComp,
          environment: afterEnv,
          apkPath: afterApk,
        ),
        requestedMode: options.runMode,
        waitFor: options.waitFor,
        runsPerVariant: options.runs,
        warmupPerVariant: options.warmup,
        ttfdTimeout: Duration(seconds: options.ttfdTimeoutSeconds),
        timeout: Duration(seconds: options.timeoutSeconds),
        clearData: options.clearData,
        captureFilmstrip: captureFilmstrip,
        recordSeconds: options.recordSeconds,
        frameIntervalSeconds: options.frameIntervalSeconds,
        title: options.title,
        subtitle: options.subtitle,
        onStatus: (msg) => _out.writeln('  $msg'),
        onRunCompleted: ({
          required isAfter,
          required label,
          required entry,
          required mode,
          required completedLaunches,
          required totalPlannedLaunches,
        }) {
          _printCompareProgress(
            isAfter: isAfter,
            entry: entry,
            mode: mode,
            completed: completedLaunches,
            total: totalPlannedLaunches,
          );
        },
      );
      _activeCompareExecutor = null;

      return await _finalizeAndRenderComparison(
        options: options,
        comparison: comparison,
        writeJsonFile: true,
      );
    } on CliUsageException catch (e) {
      _err.writeln('Error: ${e.message}');
      return 2;
    } on AdbException catch (e) {
      _err.writeln('Error: ${e.message}');
      return 2;
    } on AndroidProjectException catch (e) {
      _err.writeln('Error: ${e.message}');
      return 2;
    } on FormatException catch (e) {
      _err.writeln('Error: ${e.message}');
      return 2;
    } on FileSystemException catch (e) {
      _err.writeln('Error: File I/O failed: ${e.message}');
      return 2;
    }
  }

  Future<int> _runBenchmarkCommand(CliOptions options) async {
    final adb = _adbClient ?? ProcessAdbClient();
    final projectDir = options.projectDir ?? Directory.current.path;
    final projectTools = AndroidProjectTools(
      projectDir: projectDir,
      verbose: options.verbose,
    );

    try {
      // 1. Validate baseline/budget inputs early before spending time building.
      _validateOptionalInputFiles(options);

      // 2. Pick Android device.
      final device = await _selectDevice(adb, options.deviceId);
      _out.writeln(
        'Device: ${device.serial}'
        '${device.model == null ? '' : ' (${device.model})'}',
      );

      // 3. Build APK unless skipped.
      String? apkPath = options.apkPath;
      if (!options.noBuild && apkPath == null) {
        final injectDefine = options.runMode != CliRunMode.basic;
        _out.writeln(
          'Building Android APK (${options.buildMode.name})'
          '${injectDefine ? ' with COLD_START_TRACER_CLI=true' : ''}...',
        );
        apkPath = await projectTools.buildApk(
          buildMode: options.buildMode,
          flavor: options.flavor,
          target: options.target,
          dartDefines: options.dartDefines,
          injectCliDefine: injectDefine,
          onLog: (line) => _out.writeln('  $line'),
        );
        _out.writeln('Built APK: $apkPath');
      } else if (apkPath != null && !File(apkPath).existsSync()) {
        _err.writeln('Error: APK file not found: $apkPath');
        return 2;
      }

      // 4. Discover applicationId and launcher activity.
      final apkIdentity =
          apkPath != null
              ? await projectTools.inspectApk(apkPath)
              : const AndroidAppIdentity();
      final gradleIdentity = projectTools.inspectGradleProject(
        flavor: options.flavor,
      );

      final packageName =
          options.packageName ??
          apkIdentity.packageName ??
          gradleIdentity.packageName;
      if (packageName == null || packageName.isEmpty) {
        _err.writeln(
          'Error: Could not determine Android package name (applicationId). '
          'Pass --package <com.example.app> explicitly.',
        );
        return 2;
      }

      // 5. Install APK unless skipped.
      if (!options.noInstall && apkPath != null) {
        _out.writeln('Installing APK onto ${device.serial}...');
        await adb.installApk(
          device.serial,
          apkPath,
          packageName: packageName,
          uninstallOnConflict: true,
        );
      }

      // Resolve launcher activity (flag -> APK badging -> device package manager -> manifest).
      String? componentName;
      if (options.activityName != null && options.activityName!.isNotEmpty) {
        final act = options.activityName!;
        componentName = act.contains('/') ? act : '$packageName/$act';
      } else if (apkIdentity.componentName != null) {
        componentName = apkIdentity.componentName;
      } else {
        componentName = await adb.resolveLauncherActivity(
          device.serial,
          packageName,
        );
        if (componentName == null && gradleIdentity.activityName != null) {
          final act = gradleIdentity.activityName!;
          componentName = act.contains('/') ? act : '$packageName/$act';
        }
      }

      if (componentName == null || componentName.isEmpty) {
        _err.writeln(
          'Error: Could not determine launcher activity for "$packageName". '
          'Pass --activity <.MainActivity> explicitly.',
        );
        return 2;
      }

      // 6. Collect device and git environment metadata.
      final git = await projectTools.readGitMetadata();
      final env = await adb.readDeviceEnvironment(
        device.serial,
        buildMode:
            options.noBuild && options.apkPath == null
                ? ColdStartBuildMode.unknown
                : options.buildMode,
        packageName: packageName,
        activityName: componentName,
        gitBranch: git.branch,
        gitCommit: git.commit,
        gitDirty: git.isDirty,
      );

      final captureFilmstrip = options.filmstrip == true;
      _out.writeln(
        'Measuring $componentName '
        '(${options.warmup > 0 ? '${options.warmup} warmup + ' : ''}'
        '${options.runs} run${options.runs == 1 ? '' : 's'}, '
        'mode: ${options.runMode.name}'
        '${captureFilmstrip ? ', filmstrip' : ''})...',
      );

      // 7. Execute warmup + measured launches.
      final executor = BenchmarkExecutor(
        adb: adb,
        screenAnalyzer: _screenAnalyzer,
        settleDelay: _settleDelay,
        basicDetectGrace: _basicDetectGrace,
        preRecordDelay: _preRecordDelay,
        postRecordBuffer: _postRecordBuffer,
      );
      _activeExecutor = executor;
      final benchmark = await executor.execute(
        deviceId: device.serial,
        packageName: packageName,
        componentName: componentName,
        environment: env,
        requestedMode: options.runMode,
        waitFor: options.waitFor,
        runs: options.runs,
        warmup: options.warmup,
        ttfdTimeout: Duration(seconds: options.ttfdTimeoutSeconds),
        timeout: Duration(seconds: options.timeoutSeconds),
        clearData: options.clearData,
        captureFilmstrip: captureFilmstrip,
        recordSeconds: options.recordSeconds,
        frameIntervalSeconds: options.frameIntervalSeconds,
        onRunCompleted: (entry, currentMode, total, done) {
          _printRunProgress(entry, currentMode);
        },
      );
      _activeExecutor = null;

      return await _finalizeAndRender(
        options: options,
        benchmark: benchmark,
        writeJsonFile: true,
      );
    } on CliUsageException catch (e) {
      _err.writeln('Error: ${e.message}');
      return 2;
    } on AdbException catch (e) {
      _err.writeln('Error: ${e.message}');
      return 2;
    } on AndroidProjectException catch (e) {
      _err.writeln('Error: ${e.message}');
      return 2;
    } on FormatException catch (e) {
      _err.writeln('Error: ${e.message}');
      return 2;
    } on FileSystemException catch (e) {
      _err.writeln('Error: File I/O failed: ${e.message}');
      return 2;
    }
  }

  void _validateOptionalInputFiles(CliOptions options) {
    if (options.baselinePath != null &&
        !File(options.baselinePath!).existsSync()) {
      throw CliUsageException(
        'Baseline JSON file not found: ${options.baselinePath}',
      );
    }
    if (options.budgetPath != null && !File(options.budgetPath!).existsSync()) {
      throw CliUsageException('Budget file not found: ${options.budgetPath}');
    }
    // Also validate budget JSON syntax early.
    BudgetLoader.load(options);
  }

  Future<AndroidDevice> _selectDevice(
    AdbClient adb,
    String? requestedSerial,
  ) async {
    final allDevices = await adb.listDevices();
    final ready = allDevices.where((d) => d.isReady).toList();

    if (requestedSerial != null && requestedSerial.isNotEmpty) {
      for (final d in ready) {
        if (d.serial == requestedSerial) return d;
      }
      final available =
          allDevices.isEmpty
              ? 'none'
              : allDevices.map((d) => d.toString()).join(', ');
      throw AdbException(
        'Requested device "$requestedSerial" is not ready. Available: $available',
      );
    }

    if (ready.isEmpty) {
      if (allDevices.isNotEmpty) {
        throw AdbException(
          'Found Android device(s) but none are ready: '
          '${allDevices.map((d) => d.toString()).join(', ')}.',
        );
      }
      throw const AdbException(
        'No connected Android device or emulator found. '
        'Start an emulator or connect a device via USB debugging.',
      );
    }

    if (ready.length > 1) {
      final list = ready.map((d) => '  - $d').join('\n');
      throw AdbException(
        'Multiple Android devices connected. Select one with -d <serial>:\n$list',
      );
    }

    return ready.first;
  }

  Future<int> _finalizeAndRenderComparison({
    required CliOptions options,
    required ColdStartComparisonReport comparison,
    required bool writeJsonFile,
  }) async {
    final budget = BudgetLoader.load(options);
    final budgetResult = budget?.evaluate(comparison.after);

    final html = const ColdStartComparisonHtmlExporter().formatComparison(
      comparison,
      language: options.language,
      budgetResult: budgetResult,
    );

    final htmlFile = File(options.outputPath);
    htmlFile.parent.createSync(recursive: true);
    htmlFile.writeAsStringSync(html);

    String? writtenJsonPath;
    if (writeJsonFile) {
      final jsonPath = options.resolvedJsonOutputPath;
      final jsonFile = File(jsonPath);
      jsonFile.parent.createSync(recursive: true);
      jsonFile.writeAsStringSync(comparison.toJsonString());
      writtenJsonPath = jsonFile.path;
    }

    _printComparisonSummary(
      comparison: comparison,
      budgetResult: budgetResult,
      htmlPath: htmlFile.path,
      jsonPath: writtenJsonPath,
    );

    if (_resolveShouldOpen(options)) {
      await _browserOpener(htmlFile.absolute.path);
    }

    if (budgetResult != null && !budgetResult.passed) return 1;
    return 0;
  }

  Future<int> _finalizeAndRender({
    required CliOptions options,
    required ColdStartBenchmarkReport benchmark,
    required bool writeJsonFile,
  }) async {
    ColdStartBenchmarkReport? baseline;
    if (options.baselinePath != null) {
      final file = File(options.baselinePath!);
      if (!file.existsSync()) {
        throw CliUsageException(
          'Baseline JSON file not found: ${options.baselinePath}',
        );
      }
      baseline = ColdStartBenchmarkReport.fromJsonString(
        file.readAsStringSync(),
      );
    }

    final budget = BudgetLoader.load(options);
    final budgetResult = budget?.evaluate(benchmark);
    final diffStat =
        options.hasExplicitBudgetStat
            ? options.budgetStat
            : (budget?.stat ?? options.budgetStat);
    final baselineDiff =
        baseline == null
            ? null
            : ColdStartBaselineDiff.compare(
              current: benchmark,
              baseline: baseline,
              stat: diffStat,
            );

    final html = const ColdStartHtmlExporter().formatBenchmark(
      benchmark,
      title: options.title,
      baselineDiff: baselineDiff,
      budgetResult: budgetResult,
      includeSpans: !options.noSpans,
    );

    final htmlFile = File(options.outputPath);
    htmlFile.parent.createSync(recursive: true);
    htmlFile.writeAsStringSync(html);

    String? writtenJsonPath;
    if (writeJsonFile) {
      final jsonPath = options.resolvedJsonOutputPath;
      final jsonFile = File(jsonPath);
      jsonFile.parent.createSync(recursive: true);
      jsonFile.writeAsStringSync(benchmark.toJsonString());
      writtenJsonPath = jsonFile.path;
    }

    if (options.runMode == CliRunMode.auto &&
        benchmark.mode == ColdStartBenchmarkMode.basic &&
        writeJsonFile) {
      _out.writeln('');
      _out.writeln(
        'Note: No ColdStartTracer markers detected in logcat; using Android OS '
        'TTID/TTFD (Basic mode).',
      );
    }

    _printSummary(
      benchmark: benchmark,
      diff: baselineDiff,
      budgetResult: budgetResult,
      htmlPath: htmlFile.path,
      jsonPath: writtenJsonPath,
    );

    final shouldOpen = _resolveShouldOpen(options);
    if (shouldOpen) {
      await _browserOpener(htmlFile.absolute.path);
    }

    if (budgetResult != null && !budgetResult.passed) {
      return 1;
    }
    return 0;
  }

  bool _resolveShouldOpen(CliOptions options) {
    if (options.openInBrowser != null) return options.openInBrowser!;
    final ci = (_environment['CI'] ?? '').trim().toLowerCase();
    if (ci == 'true' || ci == '1') return false;
    return true;
  }

  void _printCompareProgress({
    required bool isAfter,
    required ColdStartRunEntry entry,
    required ColdStartBenchmarkMode mode,
    required int completed,
    required int total,
  }) {
    final side = (isAfter ? 'AFTER' : 'BEFORE').padRight(6);
    final kind = entry.isWarmup ? 'W#${entry.index}' : '#${entry.index}';
    final prefix = '[$completed/$total] $side ${kind.padRight(3)}';
    if (entry.hasFailed) {
      _out.writeln('  $prefix  FAILED: ${entry.error}');
      return;
    }
    final ttid = entry.effectiveTtidMs(mode);
    final ttfd = entry.effectiveTtfdMs(mode);
    final parts = <String>[
      'TTID: ${ttid == null ? '-' : '${ttid.toStringAsFixed(0)} ms'}',
      'TTFD: ${ttfd == null ? '-' : '${ttfd.toStringAsFixed(0)} ms'}',
      if (entry.filmstrip.isNotEmpty) '${entry.filmstrip.length} frames',
    ];
    final note =
        entry.isWarmup
            ? 'warmup'
            : (entry.isReliable
                ? 'ok'
                : 'warning: ${entry.warnings.join('; ')}');
    _out.writeln('  $prefix  ${parts.join('  |  ')}  [$note]');
  }

  void _printComparisonSummary({
    required ColdStartComparisonReport comparison,
    required ColdStartBenchmarkBudgetResult? budgetResult,
    required String htmlPath,
    required String? jsonPath,
  }) {
    _out.writeln('');
    _out.writeln(
      'Cold Start Comparison — ${comparison.beforeLabel} vs ${comparison.afterLabel}',
    );

    void rowLine(String name, ComparisonMetricRow row) {
      final b = row.beforeSummary;
      final a = row.afterSummary;
      if (b == null && a == null) return;
      final bStr = b == null ? '—' : '${b.p50.toStringAsFixed(0)} ms';
      final aStr = a == null ? '—' : '${a.p50.toStringAsFixed(0)} ms';
      final imp = row.p50ImprovementPercent;
      final impStr =
          imp == null
              ? ''
              : (imp >= 0
                  ? '  (${imp.toStringAsFixed(1)}% faster)'
                  : '  (${imp.abs().toStringAsFixed(1)}% slower)');
      _out.writeln('  ${name.padRight(10)} $bStr -> $aStr$impStr');
    }

    rowLine('TTFD:', comparison.ttfdRow);
    rowLine('TTID:', comparison.ttidRow);
    final preMain = comparison.preMainRow;
    if (preMain != null) rowLine('Pre-main:', preMain);

    if (budgetResult != null) {
      _out.writeln('');
      _out.writeln(
        'CI Budget (${budgetResult.stat.name.toUpperCase()}): '
        '${budgetResult.passed ? 'PASSED' : 'FAILED'}',
      );
      for (final check in budgetResult.checks) {
        _out.writeln('  ${check.formatLine()}');
      }
    }

    _out.writeln('');
    _out.writeln('HTML report: $htmlPath');
    if (jsonPath != null) {
      _out.writeln('JSON report: $jsonPath');
    }
  }

  void _printRunProgress(ColdStartRunEntry entry, ColdStartBenchmarkMode mode) {
    final tag =
        entry.isWarmup
            ? 'Warmup #${entry.index}'.padRight(10)
            : 'Run    #${entry.index}'.padRight(10);
    if (entry.hasFailed) {
      _out.writeln('  $tag  FAILED: ${entry.error}');
      return;
    }

    final parts = <String>[];
    final rep = entry.report;
    if (mode == ColdStartBenchmarkMode.full && rep != null) {
      if (rep.preMainMs != null) {
        parts.add('Pre-main: ${rep.preMainMs!.toStringAsFixed(1)} ms');
      }
      parts.add(
        'TTID: ${rep.ttidMs == null ? '-' : '${rep.ttidMs!.toStringAsFixed(1)} ms'}',
      );
      parts.add(
        'TTFD: ${rep.ttfdMs == null ? '-' : '${rep.ttfdMs!.toStringAsFixed(1)} ms'}',
      );
    } else {
      final osTtid = entry.osDisplayedMs ?? entry.osTotalTimeMs;
      parts.add(
        'TTID (OS): ${osTtid == null ? '-' : '${osTtid.toStringAsFixed(0)} ms'}',
      );
      if (entry.visualTtfdMs != null) {
        parts.add(
          'TTFD (Visual): ${entry.visualTtfdMs!.toStringAsFixed(0)} ms',
        );
      } else if (entry.osFullyDrawnMs != null) {
        parts.add('TTFD (OS): ${entry.osFullyDrawnMs!.toStringAsFixed(0)} ms');
      }
    }

    final note =
        entry.isWarmup
            ? '(excluded)'
            : (entry.isReliable
                ? 'ok'
                : 'warning: ${entry.warnings.join('; ')}');
    _out.writeln('  $tag  ${parts.join('  |  ')}  [$note]');
  }

  void _printSummary({
    required ColdStartBenchmarkReport benchmark,
    required ColdStartBaselineDiff? diff,
    required ColdStartBenchmarkBudgetResult? budgetResult,
    required String htmlPath,
    required String? jsonPath,
  }) {
    final s = benchmark.summary;
    final stat = diff?.stat ?? budgetResult?.stat ?? ColdStartMetricStat.p50;
    final statTag = s.measuredRuns > 1 ? ' (${stat.name.toUpperCase()})' : '';

    _out.writeln('');
    _out.writeln(
      'Cold Start Summary — ${benchmark.mode.name.toUpperCase()} mode$statTag',
    );

    void line(
      String key,
      String label,
      MetricSummary? metric, {
      bool showWhenMissing = false,
    }) {
      if (metric == null) {
        if (showWhenMissing) {
          _out.writeln('  ${label.padRight(14)} not recorded');
        }
        return;
      }
      final value = metric.valueFor(stat).toStringAsFixed(1);
      final delta = diff?.metrics[key];
      final diffStr =
          delta == null
              ? ''
              : '  (${delta.deltaMs >= 0 ? '+' : ''}${delta.deltaMs.toStringAsFixed(1)} ms'
                  '${delta.deltaPercent == null ? '' : ', ${delta.deltaPercent! >= 0 ? '+' : ''}${delta.deltaPercent!.toStringAsFixed(1)}%'})';
      _out.writeln('  ${label.padRight(14)} $value ms$diffStr');
    }

    if (benchmark.mode == ColdStartBenchmarkMode.full) {
      line('ttidFromProcessStartMs', 'Cold TTID:', s.ttidFromProcessStartMs);
      line('ttfdFromProcessStartMs', 'Cold TTFD:', s.ttfdFromProcessStartMs);
      line('preMainMs', 'Pre-main:', s.preMainMs);
      line('ttidMs', 'TTID:', s.ttidMs, showWhenMissing: true);
      line('ttfdMs', 'TTFD:', s.ttfdMs, showWhenMissing: true);
    } else {
      line(
        'osTotalTimeMs',
        'TTID (OS):',
        s.osTotalTimeMs,
        showWhenMissing: true,
      );
      if (s.visualTtfdMs != null) {
        line('visualTtfdMs', 'TTFD (Visual):', s.visualTtfdMs);
      } else {
        line(
          'osFullyDrawnMs',
          'TTFD (OS):',
          s.osFullyDrawnMs,
          showWhenMissing: true,
        );
      }
      line('osWaitTimeMs', 'OS WaitTime:', s.osWaitTimeMs);
    }

    if (budgetResult != null) {
      _out.writeln('');
      _out.writeln(
        'CI Budget (${budgetResult.stat.name.toUpperCase()}): '
        '${budgetResult.passed ? 'PASSED' : 'FAILED'}',
      );
      for (final check in budgetResult.checks) {
        _out.writeln('  ${check.formatLine()}');
      }
    }

    _out.writeln('');
    _out.writeln('HTML report: $htmlPath');
    if (jsonPath != null) {
      _out.writeln('JSON report: $jsonPath');
    }
  }

  static Future<bool> _defaultOpenBrowser(String filePath) async {
    try {
      if (Platform.isMacOS) {
        final res = await Process.run('open', <String>[filePath]);
        return res.exitCode == 0;
      }
      if (Platform.isLinux) {
        final res = await Process.run('xdg-open', <String>[filePath]);
        return res.exitCode == 0;
      }
      if (Platform.isWindows) {
        final res = await Process.run('cmd', <String>[
          '/c',
          'start',
          '',
          filePath,
        ]);
        return res.exitCode == 0;
      }
    } on ProcessException {
      return false;
    }
    return false;
  }
}
