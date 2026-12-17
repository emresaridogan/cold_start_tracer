import 'dart:async';
import 'dart:io';

import 'package:cold_start_tracer/cold_start_tracer.dart';
import 'package:cold_start_tracer/src/cli/android_adb.dart';
import 'package:cold_start_tracer/src/cli/benchmark_executor.dart';
import 'package:cold_start_tracer/src/cli/cli_args.dart';
import 'package:cold_start_tracer/src/cli/cli_log_protocol.dart';
import 'package:cold_start_tracer/src/cli/cli_runner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CliArgParser', () {
    test('defaults to run with 1 run and 0 warmups', () {
      final opts = CliArgParser.parse(const []);
      expect(opts.command, CliCommand.run);
      expect(opts.runs, 1);
      expect(opts.warmup, 0);
      expect(opts.buildMode, ColdStartBuildMode.release);
      expect(opts.runMode, CliRunMode.auto);
      expect(opts.openInBrowser, isNull);
    });

    test('parses run options, inline budgets and --no-open', () {
      final opts = CliArgParser.parse(const [
        'run',
        '--runs=5',
        '--warmup',
        '1',
        '-d',
        'emulator-5554',
        '--profile',
        '--mode',
        'basic',
        '--budget-stat=p90',
        '--budget-os-total',
        '900',
        '--budget-span',
        'firebase_init=120',
        '--no-spans',
        '--no-open',
        '-o',
        'out/my.html',
      ]);

      expect(opts.runs, 5);
      expect(opts.warmup, 1);
      expect(opts.deviceId, 'emulator-5554');
      expect(opts.buildMode, ColdStartBuildMode.profile);
      expect(opts.runMode, CliRunMode.basic);
      expect(opts.budgetStat, ColdStartMetricStat.p90);
      expect(opts.hasExplicitBudgetStat, isTrue);
      expect(opts.budgetOsTotalMs, 900);
      expect(opts.budgetSpanMs, const {'firebase_init': 120.0});
      expect(opts.noSpans, isTrue);
      expect(opts.openInBrowser, isFalse);
      expect(opts.resolvedJsonOutputPath, 'out/my.json');
    });

    test('parses report command regardless of flag position', () {
      final opts = CliArgParser.parse(const [
        'report',
        '--baseline',
        'base.json',
        'curr.json',
        '--open',
      ]);
      expect(opts.command, CliCommand.report);
      expect(opts.inputPath, 'curr.json');
      expect(opts.baselinePath, 'base.json');
      expect(opts.openInBrowser, isTrue);
    });

    test('throws CliUsageException on bad flags or missing report input', () {
      expect(
        () => CliArgParser.parse(const ['report']),
        throwsA(isA<CliUsageException>()),
      );
      expect(
        () => CliArgParser.parse(const ['--runs', '0']),
        throwsA(isA<CliUsageException>()),
      );
      expect(
        () => CliArgParser.parse(const ['--unknown']),
        throwsA(isA<CliUsageException>()),
      );
      expect(
        () => CliArgParser.parse(const ['--budget-span', 'bad']),
        throwsA(isA<CliUsageException>()),
      );
    });
  });

  group('BenchmarkExecutor', () {
    test(
      'auto mode captures full TTID + TTFD across warmup and runs',
      () async {
        final fakeAdb = _FakeAdbClient(
          onStartActivity: (launchNumber, emitLine) {
            emitLine('I/flutter : ${CliLogProtocol.startMarker}');
            final ttidJson = const ColdStartJsonExporter().toJsonString(
              const ColdStartReport(
                sessionStartTimestampIso: '2026-12-17T10:00:00.000Z',
                preMainMs: 180,
                ttidMs: 90,
                ttfdMs: null,
                totalDurationMs: 90,
                spans: [],
              ),
              pretty: false,
            );
            for (final l in CliLogProtocol.encodeReport(
              event: CliReportEvent.ttid,
              sequence: 1,
              compactJson: ttidJson,
            )) {
              emitLine('I/flutter : $l');
            }
            final ttfdJson = const ColdStartJsonExporter().toJsonString(
              ColdStartReport(
                sessionStartTimestampIso: '2026-12-17T10:00:00.000Z',
                preMainMs: 180,
                ttidMs: 90,
                ttfdMs: 300.0 + launchNumber * 10,
                totalDurationMs: 300.0 + launchNumber * 10,
                spans: const [
                  TraceSpan(
                    id: 's1',
                    name: 'load_feed',
                    phase: ColdStartPhase.custom,
                    startMs: 95,
                    endMs: 295,
                    durationMs: 200,
                    status: TraceSpanStatus.completed,
                  ),
                ],
              ),
              pretty: false,
            );
            for (final l in CliLogProtocol.encodeReport(
              event: CliReportEvent.ttfd,
              sequence: 2,
              compactJson: ttfdJson,
            )) {
              emitLine('I/flutter : $l');
            }
            return const AmStartResult(
              status: 'ok',
              launchState: 'COLD',
              totalTimeMs: 520,
              waitTimeMs: 530,
            );
          },
        );

        final executor = BenchmarkExecutor(
          adb: fakeAdb,
          settleDelay: Duration.zero,
          basicDetectGrace: const Duration(milliseconds: 20),
        );

        final report = await executor.execute(
          deviceId: 'emu-1',
          packageName: 'com.demo.app',
          componentName: 'com.demo.app/.MainActivity',
          environment: const ColdStartEnvironment(packageName: 'com.demo.app'),
          requestedMode: CliRunMode.auto,
          waitFor: CliWaitFor.auto,
          runs: 2,
          warmup: 1,
          ttfdTimeout: const Duration(milliseconds: 50),
          timeout: const Duration(seconds: 2),
          clearData: true,
        );

        expect(report.mode, ColdStartBenchmarkMode.full);
        expect(report.runs, hasLength(3));
        expect(report.runs.first.isWarmup, isTrue);
        expect(report.summary.warmupRuns, 1);
        expect(report.summary.reliableRuns, 2);
        expect(report.summary.ttfdMs!.p50, 325);
        expect(fakeAdb.clearDataCalls, 3);
        expect(fakeAdb.forceStopCalls, 3);
      },
    );

    test(
      'auto mode falls back to basic OS timing when app has no ColdStartTracer',
      () async {
        final fakeAdb = _FakeAdbClient(
          onStartActivity: (launchNumber, emitLine) {
            emitLine(
              'I/ActivityTaskManager: Displayed com.plain.app/.MainActivity: +640ms',
            );
            emitLine(
              'I/ActivityTaskManager: Fully drawn com.plain.app/.MainActivity: +1s120ms',
            );
            return const AmStartResult(
              status: 'ok',
              launchState: 'COLD',
              totalTimeMs: 640,
              waitTimeMs: 655,
            );
          },
        );

        final executor = BenchmarkExecutor(
          adb: fakeAdb,
          settleDelay: Duration.zero,
          basicDetectGrace: const Duration(milliseconds: 10),
        );

        final report = await executor.execute(
          deviceId: 'emu-1',
          packageName: 'com.plain.app',
          componentName: 'com.plain.app/.MainActivity',
          environment: const ColdStartEnvironment(packageName: 'com.plain.app'),
          requestedMode: CliRunMode.auto,
          waitFor: CliWaitFor.auto,
          runs: 2,
          warmup: 0,
          ttfdTimeout: const Duration(milliseconds: 30),
          timeout: const Duration(seconds: 1),
          clearData: false,
        );

        expect(report.mode, ColdStartBenchmarkMode.basic);
        expect(report.runs, hasLength(2));
        expect(report.summary.osTotalTimeMs!.p50, 640);
        expect(report.summary.osFullyDrawnMs!.p50, 1120);
        expect(report.summary.osWaitTimeMs!.p50, 655);
        expect(report.runs.first.osDisplayedMs, 640);
        expect(report.runs.first.osFullyDrawnMs, 1120);
      },
    );

    test(
      'auto wait-for falls back to TTID when app has no TtfdBoundary',
      () async {
        final fakeAdb = _FakeAdbClient(
          onStartActivity: (_, emitLine) {
            emitLine('I/flutter : ${CliLogProtocol.startMarker}');
            final ttidJson = const ColdStartJsonExporter().toJsonString(
              const ColdStartReport(
                sessionStartTimestampIso: '2026-12-17T10:00:00.000Z',
                preMainMs: 120,
                ttidMs: 85,
                ttfdMs: null,
                totalDurationMs: 85,
                spans: [],
              ),
              pretty: false,
            );
            for (final l in CliLogProtocol.encodeReport(
              event: CliReportEvent.ttid,
              sequence: 1,
              compactJson: ttidJson,
            )) {
              emitLine('I/flutter : $l');
            }
            return const AmStartResult(
              status: 'ok',
              launchState: 'COLD',
              totalTimeMs: 210,
            );
          },
        );

        final executor = BenchmarkExecutor(
          adb: fakeAdb,
          settleDelay: Duration.zero,
          basicDetectGrace: const Duration(milliseconds: 10),
        );

        final report = await executor.execute(
          deviceId: 'emu-1',
          packageName: 'com.demo.app',
          componentName: 'com.demo.app/.MainActivity',
          environment: const ColdStartEnvironment(),
          requestedMode: CliRunMode.auto,
          waitFor: CliWaitFor.auto,
          runs: 1,
          warmup: 0,
          ttfdTimeout: const Duration(milliseconds: 25),
          timeout: const Duration(seconds: 1),
          clearData: false,
        );

        expect(report.mode, ColdStartBenchmarkMode.full);
        expect(report.summary.ttidMs!.p50, 85);
        expect(report.summary.ttfdMs, isNull);
        expect(report.summary.reliableRuns, 1);
      },
    );
  });

  group('CliRunner end-to-end', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('cst_cli_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    test(
      'report generates HTML, diffs baseline, enforces budget and auto-opens',
      () async {
        final currentFile = File('${tempDir.path}/current.json')
          ..writeAsStringSync(
            const ColdStartJsonExporter().toJsonString(
              const ColdStartReport(
                sessionStartTimestampIso: '2026-12-17T10:00:00.000Z',
                preMainMs: 220,
                ttidMs: 110,
                ttfdMs: 450,
                totalDurationMs: 450,
                spans: [],
              ),
            ),
          );
        final baselineFile = File('${tempDir.path}/baseline.json')
          ..writeAsStringSync(
            const ColdStartJsonExporter().toJsonString(
              const ColdStartReport(
                sessionStartTimestampIso: '2026-12-16T10:00:00.000Z',
                preMainMs: 180,
                ttidMs: 100,
                ttfdMs: 380,
                totalDurationMs: 380,
                spans: [],
              ),
            ),
          );

        final opened = <String>[];
        final out = StringBuffer();
        final err = StringBuffer();
        final htmlPath = '${tempDir.path}/out/report.html';

        final runner = CliRunner(
          out: out,
          err: err,
          environment: const <String, String>{},
          browserOpener: (path) async {
            opened.add(path);
            return true;
          },
        );

        // Budget violation -> exit code 1, HTML still generated and opened.
        final failCode = await runner.run([
          'report',
          currentFile.path,
          '--baseline',
          baselineFile.path,
          '--budget-cold-ttfd',
          '600',
          '-o',
          htmlPath,
        ]);

        expect(failCode, 1);
        expect(err.toString(), isEmpty);
        expect(File(htmlPath).existsSync(), isTrue);
        expect(File(htmlPath).readAsStringSync(), contains('"baselineDiff"'));
        expect(out.toString(), contains('CI Budget (P50): FAILED'));
        expect(opened, hasLength(1));

        // CI=true suppresses auto-open; passing budget exits 0.
        opened.clear();
        final ciRunner = CliRunner(
          out: StringBuffer(),
          err: StringBuffer(),
          environment: const <String, String>{'CI': 'true'},
          browserOpener: (path) async {
            opened.add(path);
            return true;
          },
        );
        final passCode = await ciRunner.run([
          'report',
          currentFile.path,
          '--budget-cold-ttfd',
          '800',
          '-o',
          htmlPath,
        ]);
        expect(passCode, 0);
        expect(opened, isEmpty);
      },
    );

    test(
      'run command drives fake ADB in basic mode and writes JSON + HTML',
      () async {
        final fakeAdb = _FakeAdbClient(
          onStartActivity:
              (_, __) => const AmStartResult(
                status: 'ok',
                launchState: 'COLD',
                totalTimeMs: 510,
                waitTimeMs: 525,
              ),
        );
        final out = StringBuffer();
        final err = StringBuffer();
        final opened = <String>[];
        final htmlPath = '${tempDir.path}/bench/report.html';
        final jsonPath = '${tempDir.path}/bench/report.json';

        final runner = CliRunner(
          adbClient: fakeAdb,
          out: out,
          err: err,
          settleDelay: Duration.zero,
          basicDetectGrace: const Duration(milliseconds: 10),
          environment: const <String, String>{},
          browserOpener: (path) async {
            opened.add(path);
            return true;
          },
        );

        final code = await runner.run([
          '--no-build',
          '--no-install',
          '--package',
          'com.example.zero',
          '--activity',
          '.MainActivity',
          '--budget-os-total',
          '600',
          '--no-open',
          '-o',
          htmlPath,
        ]);

        expect(code, 0, reason: err.toString());
        expect(File(htmlPath).existsSync(), isTrue);
        expect(File(jsonPath).existsSync(), isTrue);
        expect(opened, isEmpty);
        expect(out.toString(), contains('BASIC mode'));
        expect(out.toString(), contains('CI Budget (P50): PASSED'));

        final saved = ColdStartBenchmarkReport.fromJsonString(
          File(jsonPath).readAsStringSync(),
        );
        expect(saved.mode, ColdStartBenchmarkMode.basic);
        expect(saved.runs, hasLength(1));
        expect(saved.summary.osTotalTimeMs!.p50, 510);
      },
    );

    test('returns exit code 2 when no Android device is attached', () async {
      final runner = CliRunner(
        adbClient: _FakeAdbClient(
          devices: const [],
          onStartActivity: (_, __) => const AmStartResult(),
        ),
        out: StringBuffer(),
        err: StringBuffer(),
      );
      final code = await runner.run(const ['--no-build', '--no-install']);
      expect(code, 2);
    });
  });
}

final class _FakeAdbClient implements AdbClient {
  _FakeAdbClient({
    required this.onStartActivity,
    this.devices = const [
      AndroidDevice(serial: 'emu-1', state: 'device', model: 'Pixel 8'),
    ],
  });

  final AmStartResult Function(
    int launchNumber,
    void Function(String line) emitLogcatLine,
  )
  onStartActivity;
  final List<AndroidDevice> devices;

  int forceStopCalls = 0;
  int clearDataCalls = 0;
  int _launchCounter = 0;
  _FakeLogcatSession? _currentLogcat;

  @override
  Future<List<AndroidDevice>> listDevices() async => devices;

  @override
  Future<ColdStartEnvironment> readDeviceEnvironment(
    String serial, {
    required ColdStartBuildMode buildMode,
    String? packageName,
    String? activityName,
    String? gitBranch,
    String? gitCommit,
    bool gitDirty = false,
  }) async {
    return ColdStartEnvironment(
      deviceId: serial,
      deviceManufacturer: 'Google',
      deviceModel: 'Pixel 8',
      osVersion: '15',
      apiLevel: 35,
      abi: 'arm64-v8a',
      buildMode: buildMode,
      packageName: packageName,
      activityName: activityName,
      gitBranch: gitBranch,
      gitCommit: gitCommit,
      gitDirty: gitDirty,
    );
  }

  @override
  Future<void> installApk(
    String serial,
    String apkPath, {
    String? packageName,
    bool uninstallOnConflict = false,
  }) async {}

  @override
  Future<void> uninstallPackage(String serial, String packageName) async {}

  @override
  Future<String?> resolveLauncherActivity(
    String serial,
    String packageName,
  ) async => '$packageName/.MainActivity';

  @override
  Future<void> forceStop(String serial, String packageName) async {
    forceStopCalls++;
  }

  @override
  Future<void> pressHome(String serial) async {}

  @override
  Future<void> clearAppData(String serial, String packageName) async {
    clearDataCalls++;
  }

  @override
  Future<void> clearLogcat(String serial) async {}

  @override
  Future<LogcatSession> startLogcat(String serial) async {
    final session = _FakeLogcatSession();
    _currentLogcat = session;
    return session;
  }

  @override
  Future<ScreenRecordSession> startScreenRecord(
    String serial, {
    required int maxSeconds,
  }) async => _FakeScreenRecordSession();

  @override
  Future<AmStartResult> startActivity(String serial, String component) async {
    _launchCounter++;
    final session = _currentLogcat!;
    return onStartActivity(_launchCounter, session.emit);
  }
}

final class _FakeLogcatSession implements LogcatSession {
  final StreamController<String> _controller =
      StreamController<String>.broadcast();

  void emit(String line) {
    if (!_controller.isClosed) _controller.add(line);
  }

  @override
  Stream<String> get lines => _controller.stream;

  @override
  Future<void> stop() async {
    if (!_controller.isClosed) await _controller.close();
  }
}

final class _FakeScreenRecordSession implements ScreenRecordSession {
  @override
  Future<bool> stopAndPull(String localOutputPath) async => false;

  @override
  Future<void> abort() async {}
}
