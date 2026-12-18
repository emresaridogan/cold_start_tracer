import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cold_start_tracer/cold_start_tracer.dart';
import 'package:cold_start_tracer/src/cli/android_adb.dart';
import 'package:cold_start_tracer/src/cli/cli_args.dart';
import 'package:cold_start_tracer/src/cli/cli_runner.dart';
import 'package:cold_start_tracer/src/cli/compare_executor.dart';
import 'package:cold_start_tracer/src/cli/screen_recording_analyzer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ColdStartComparisonReport', () {
    test('buildSequentialSchedule runs all Before before all After', () {
      expect(ColdStartComparisonReport.buildSequentialSchedule(1), [
        false,
        true,
      ]);
      expect(ColdStartComparisonReport.buildSequentialSchedule(3), [
        false,
        false,
        false,
        true,
        true,
        true,
      ]);
    });

    test('buildAbbaSchedule generates balanced alternating ABBA order', () {
      expect(ColdStartComparisonReport.buildAbbaSchedule(1), [false, true]);
      expect(ColdStartComparisonReport.buildAbbaSchedule(2), [
        false,
        true,
        true,
        false,
      ]);
      expect(ColdStartComparisonReport.buildAbbaSchedule(4), [
        false,
        true,
        true,
        false,
        false,
        true,
        true,
        false,
      ]);
      final five = ColdStartComparisonReport.buildAbbaSchedule(5);
      expect(five.where((v) => !v).length, 5);
      expect(five.where((v) => v).length, 5);
    });

    test('computes P50 and P90 improvements and round-trips JSON', () {
      const before = ColdStartBenchmarkReport(
        generatedAtIso: '2026-12-17T10:00:00.000Z',
        mode: ColdStartBenchmarkMode.basic,
        environment: ColdStartEnvironment(
          deviceModel: 'Pixel 9a',
          apiLevel: 37,
          isEmulator: true,
          buildMode: ColdStartBuildMode.release,
          packageName: 'com.demo.app',
        ),
        runs: [
          ColdStartRunEntry(
            index: 1,
            launchState: 'COLD',
            osTotalTimeMs: 2000,
            visualTtfdMs: 6000,
            filmstrip: [FilmstripFrame(offsetMs: 0, jpegBase64: 'AAAA')],
          ),
          ColdStartRunEntry(
            index: 2,
            launchState: 'COLD',
            osTotalTimeMs: 2200,
            visualTtfdMs: 6400,
            filmstrip: [FilmstripFrame(offsetMs: 0, jpegBase64: 'BBBB')],
          ),
        ],
      );
      const after = ColdStartBenchmarkReport(
        generatedAtIso: '2026-12-17T10:01:00.000Z',
        mode: ColdStartBenchmarkMode.basic,
        environment: ColdStartEnvironment(
          deviceModel: 'Pixel 9a',
          apiLevel: 37,
          isEmulator: true,
          buildMode: ColdStartBuildMode.release,
          packageName: 'com.demo.app',
        ),
        runs: [
          ColdStartRunEntry(
            index: 1,
            launchState: 'COLD',
            osTotalTimeMs: 1500,
            visualTtfdMs: 4600,
            filmstrip: [FilmstripFrame(offsetMs: 0, jpegBase64: 'CCCC')],
          ),
          ColdStartRunEntry(
            index: 2,
            launchState: 'COLD',
            osTotalTimeMs: 1600,
            visualTtfdMs: 4800,
            filmstrip: [FilmstripFrame(offsetMs: 0, jpegBase64: 'DDDD')],
          ),
        ],
      );

      const cmp = ColdStartComparisonReport(
        generatedAtIso: '2026-12-17T10:02:00.000Z',
        before: before,
        after: after,
        beforeLabel: 'Store',
        afterLabel: 'New build',
        frameIntervalSeconds: 0.5,
        recordSeconds: 8,
      );

      expect(cmp.ttfdRow.source, ComparisonMetricSource.screenRecording);
      expect(cmp.ttfdRow.p50ImprovementPercent, closeTo(24.19, 0.1));
      expect(cmp.ttidRow.source, ComparisonMetricSource.amStartTotalTime);
      expect(cmp.ttidRow.p50ImprovementPercent, closeTo(26.19, 0.1));

      final roundTripped = ColdStartComparisonReport.fromJsonString(
        cmp.toJsonString(),
      );
      expect(roundTripped.beforeLabel, 'Store');
      expect(roundTripped.afterLabel, 'New build');
      expect(roundTripped.frameIntervalSeconds, 0.5);
      expect(
        roundTripped.before.runs.first.filmstrip.single.jpegBase64,
        'AAAA',
      );
    });
  });

  group('Visual TTFD detector', () {
    test('finds launch start and earliest settled frame walking backwards', () {
      List<int> solid(int v) => List<int>.filled(64, v);
      // 0.0, 0.2: Home screen (20)
      // 0.4: Splash opens (250) -> launchStart = 0.4s
      // 1.0: Spinner (220)
      // 2.0, 2.5, 3.0: Settled login screen (110) -> visualTtfd = 1.6s (1600 ms)
      final frames = [
        solid(20),
        solid(20),
        solid(250),
        solid(220),
        solid(110),
        solid(111),
        solid(110),
      ];
      final timestamps = [0.0, 0.2, 0.4, 1.0, 2.0, 2.5, 3.0];

      final res = detectVisualLaunchAndTtfd(
        frames: frames,
        timestampsSec: timestamps,
        expectedLaunchSec: 0.35,
      );
      expect(res.launchStartSec, closeTo(0.4, 0.001));
      expect(res.visualTtfdMs, closeTo(1600, 0.01));
    });

    test('returns null visualTtfdMs if app crashed back to Home screen', () {
      List<int> solid(int v) => List<int>.filled(64, v);
      final res = detectVisualLaunchAndTtfd(
        frames: [solid(30), solid(240), solid(30)],
        timestampsSec: const [0.0, 0.5, 2.0],
        expectedLaunchSec: 0.3,
      );
      expect(res.visualTtfdMs, isNull);
    });

    // Helper: 16x32 synthetic frames simulating realistic splash vs rich UI.
    List<int> makeBlank(int fill) => List<int>.filled(16 * 32, fill);

    List<int> makeSplash(int bg) {
      final f = makeBlank(bg);
      // Small centered logo in middle rows only (1-2 vertical bands).
      for (var y = 14; y < 18; y++) {
        for (var x = 5; x < 11; x++) {
          f[y * 16 + x] = (x + y).isEven ? 245 : 30;
        }
      }
      return f;
    }

    List<int> makeRichHome({int bannerShift = 0, bool tinyAnim = false}) {
      final f = makeBlank(220);
      // Full-screen rich UI across all 8 vertical bands (header, hero, cards, nav).
      for (var y = 0; y < 32; y++) {
        for (var x = 0; x < 16; x++) {
          if (y < 4) {
            f[y * 16 + x] = (x % 3 == 0) ? 40 : 230;
          } else if (y < 12) {
            // Hero banner area (~25% of screen).
            f[y * 16 + x] = ((x + y + bannerShift) % 2 == 0) ? 55 : 190;
          } else if (y < 28) {
            // Cards grid.
            f[y * 16 + x] = ((x ~/ 2 + y ~/ 2) % 2 == 0) ? 80 : 210;
          } else {
            // Bottom navigation bar.
            f[y * 16 + x] = (x % 4 == 0) ? 35 : 235;
          }
        }
      }
      if (tinyAnim) {
        // Subtle 5% animated widget / shimmer near top right.
        for (var y = 5; y < 8; y++) {
          for (var x = 8; x < 15; x++) {
            f[y * 16 + x] = 15;
          }
        }
      }
      return f;
    }

    test('ignores subtle animation or late blank frame after home settles', () {
      final home = makeBlank(15);
      final whiteSplash = makeSplash(250);
      final blueSplash = makeSplash(90);
      final homeA = makeRichHome(tinyAnim: false);
      final homeB = makeRichHome(tinyAnim: true);
      final blankTrailing = makeBlank(248);

      // Launch at 0.5s -> Home screen settles at 4.0s (3.5s after launch),
      // tiny 5% animation flickers at 5.0s/6.0s, then blank frame at 6.5s.
      final res = detectVisualLaunchAndTtfd(
        frames: [
          home,
          whiteSplash,
          blueSplash,
          homeA,
          homeB,
          homeA,
          blankTrailing,
        ],
        timestampsSec: const [0.0, 0.5, 2.0, 4.0, 5.0, 6.0, 6.5],
        expectedLaunchSec: 0.4,
        frameWidth: 16,
        frameHeight: 32,
      );
      expect(res.launchStartSec, closeTo(0.5, 0.001));
      expect(res.visualTtfdMs, closeTo(3500, 1));
    });

    test('does not mistake a 4-second static splash for TTFD', () {
      final home = makeBlank(15);
      final blueSplash = makeSplash(90);
      final richHome = makeRichHome();

      // Launch at 0.5s -> static blue splash for 4.5s -> rich home at 6.5s (6000ms).
      final res = detectVisualLaunchAndTtfd(
        frames: [
          home,
          blueSplash,
          blueSplash,
          blueSplash,
          blueSplash,
          richHome,
          richHome,
        ],
        timestampsSec: const [0.0, 0.5, 2.0, 3.5, 5.0, 6.5, 7.5],
        expectedLaunchSec: 0.4,
        frameWidth: 16,
        frameHeight: 32,
      );
      expect(res.launchStartSec, closeTo(0.5, 0.001));
      expect(res.visualTtfdMs, closeTo(6000, 1));
    });

    test('handles hero banner carousel sliding after home settled', () {
      final home = makeBlank(15);
      final splash = makeSplash(90);
      final banner1 = makeRichHome(bannerShift: 0);
      final banner2 = makeRichHome(bannerShift: 1);

      // Launch at 0.5s -> Home settles with banner1 at 3.5s (3000ms) ->
      // banner rotates at 6.0s -> TTFD should stay 3000ms.
      final res = detectVisualLaunchAndTtfd(
        frames: [home, splash, banner1, banner1, banner2, banner2],
        timestampsSec: const [0.0, 0.5, 3.5, 5.0, 6.0, 7.5],
        expectedLaunchSec: 0.4,
        frameWidth: 16,
        frameHeight: 32,
      );
      expect(res.launchStartSec, closeTo(0.5, 0.001));
      expect(res.visualTtfdMs, closeTo(3000, 1));
    });
  });

  group('ColdStartComparisonHtmlExporter', () {
    test('renders Turkish and English comparison HTML with escaped data', () {
      const bench = ColdStartBenchmarkReport(
        generatedAtIso: '2026-12-17T10:00:00.000Z',
        mode: ColdStartBenchmarkMode.basic,
        runs: [
          ColdStartRunEntry(
            index: 1,
            launchState: 'COLD',
            osTotalTimeMs: 1800,
            visualTtfdMs: 4200,
            filmstrip: [
              FilmstripFrame(offsetMs: 0, jpegBase64: 'AAA='),
              FilmstripFrame(offsetMs: 4500, jpegBase64: 'BBB='),
            ],
          ),
        ],
      );
      const cmp = ColdStartComparisonReport(
        generatedAtIso: '2026-12-17T10:00:00.000Z',
        title: 'App </script> compare',
        before: bench,
        after: bench,
        beforeLabel: 'Mağaza',
        afterLabel: 'Yeni build',
      );

      final htmlTr = const ColdStartComparisonHtmlExporter().formatComparison(
        cmp,
        language: ComparisonLanguage.tr,
      );
      expect(htmlTr, contains('<html lang="tr">'));
      expect(htmlTr, contains('"lang":"tr"'));
      expect(htmlTr, contains('App &lt;/script&gt; compare'));

      final match = RegExp(
        r'<script id="cst-compare-data" type="application/json">([\s\S]*?)</script>',
      ).firstMatch(htmlTr);
      expect(match, isNotNull);
      expect(match!.group(1), isNot(contains('</script>')));
      expect(jsonDecode(match.group(1)!), isA<Map<String, Object?>>());
    });
  });

  group('Compare CLI & Executor', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('cst_cmp_test_');
    });

    tearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    test(
      'CliArgParser parses compare options for APK, package, and offline JSON',
      () {
        final apkOpts = CliArgParser.parse(const [
          'compare',
          '--before',
          'store.apk',
          '--after',
          'new.apk',
          '--runs',
          '5',
          '--record-seconds',
          '10',
          '--frame-interval',
          '0.5',
          '--lang',
          'tr',
          '--before-label',
          'mağaza',
          '--after-label',
          'yeni build',
        ]);
        expect(apkOpts.command, CliCommand.compare);
        expect(apkOpts.beforeApkPath, 'store.apk');
        expect(apkOpts.afterApkPath, 'new.apk');
        expect(apkOpts.runs, 5);
        expect(apkOpts.recordSeconds, 10);
        expect(apkOpts.frameIntervalSeconds, 0.5);
        expect(apkOpts.language, ComparisonLanguage.tr);
        expect(apkOpts.outputPath, 'cold_start_report/comparison.html');

        final pkgOpts = CliArgParser.parse(const [
          'compare',
          '--before-package',
          'com.a',
          '--after-package',
          'com.b',
          '--no-filmstrip',
        ]);
        expect(pkgOpts.beforePackageName, 'com.a');
        expect(pkgOpts.afterPackageName, 'com.b');
        expect(pkgOpts.filmstrip, isFalse);

        final offlineOpts = CliArgParser.parse(const [
          'compare',
          'old.json',
          'new.json',
        ]);
        expect(offlineOpts.inputPath, 'old.json');
        expect(offlineOpts.secondInputPath, 'new.json');
      },
    );

    test(
      'CompareExecutor finishes all Before runs first, then switches once to After',
      () async {
        final adb = _RecordingAdbClient();
        final analyzer = _FakeAnalyzer();
        final order = <String>[];
        final executor = CompareExecutor(
          adb: adb,
          screenAnalyzer: analyzer,
          settleDelay: Duration.zero,
          basicDetectGrace: const Duration(milliseconds: 5),
          preRecordDelay: Duration.zero,
          postRecordBuffer: Duration.zero,
        );

        final result = await executor.execute(
          deviceId: 'emu-1',
          beforeTarget: const CompareTarget(
            label: 'Store',
            packageName: 'com.same.app',
            componentName: 'com.same.app/.MainActivity',
            environment: ColdStartEnvironment(packageName: 'com.same.app'),
            apkPath: '/tmp/store.apk',
          ),
          afterTarget: const CompareTarget(
            label: 'New',
            packageName: 'com.same.app',
            componentName: 'com.same.app/.MainActivity',
            environment: ColdStartEnvironment(packageName: 'com.same.app'),
            apkPath: '/tmp/new.apk',
          ),
          requestedMode: CliRunMode.basic,
          waitFor: CliWaitFor.auto,
          runsPerVariant: 2,
          warmupPerVariant: 1,
          ttfdTimeout: const Duration(milliseconds: 20),
          timeout: const Duration(seconds: 1),
          clearData: false,
          captureFilmstrip: true,
          recordSeconds: 0.01,
          frameIntervalSeconds: 0.5,
          onRunCompleted: ({
            required isAfter,
            required label,
            required entry,
            required mode,
            required completedLaunches,
            required totalPlannedLaunches,
          }) {
            order.add(
              '${isAfter ? 'AFTER' : 'BEFORE'} '
              '${entry.isWarmup ? 'W#${entry.index}' : '#${entry.index}'}',
            );
          },
        );

        // Exact sequential order: all Before runs first, then all After runs.
        expect(order, [
          'BEFORE W#1',
          'BEFORE #1',
          'BEFORE #2',
          'AFTER W#1',
          'AFTER #1',
          'AFTER #2',
        ]);
        // Only 2 installs total (once for Before, once when switching to After).
        expect(adb.installedApks, ['/tmp/store.apk', '/tmp/new.apk']);
        expect(adb.uninstalledPackages, ['com.same.app', 'com.same.app']);
        expect(result.schedule, ComparisonSchedule.sequential);
        expect(result.before.runs, hasLength(3));
        expect(result.after.runs, hasLength(3));
        expect(result.before.summary.visualTtfdMs!.p50, 6000);
        expect(result.after.summary.visualTtfdMs!.p50, 4600);
        expect(result.before.runs[1].filmstrip, hasLength(2));
      },
    );

    test(
      'CliRunner executes offline compare JSON and package compare cleanly',
      () async {
        final beforeFile = File('${tempDir.path}/before.json')
          ..writeAsStringSync(
            const ColdStartBenchmarkReport(
              generatedAtIso: '2026-12-17T10:00:00.000Z',
              mode: ColdStartBenchmarkMode.basic,
              runs: [
                ColdStartRunEntry(
                  index: 1,
                  launchState: 'COLD',
                  osTotalTimeMs: 2000,
                  visualTtfdMs: 6000,
                ),
              ],
            ).toJsonString(),
          );
        final afterFile = File('${tempDir.path}/after.json')..writeAsStringSync(
          const ColdStartBenchmarkReport(
            generatedAtIso: '2026-12-17T10:05:00.000Z',
            mode: ColdStartBenchmarkMode.basic,
            runs: [
              ColdStartRunEntry(
                index: 1,
                launchState: 'COLD',
                osTotalTimeMs: 1500,
                visualTtfdMs: 4500,
              ),
            ],
          ).toJsonString(),
        );

        final htmlOut = '${tempDir.path}/cmp.html';
        final jsonOut = '${tempDir.path}/cmp.json';
        final out = StringBuffer();
        final err = StringBuffer();
        final runner = CliRunner(out: out, err: err);

        final code = await runner.run([
          'compare',
          beforeFile.path,
          afterFile.path,
          '--lang',
          'tr',
          '--before-label',
          'mağaza',
          '--after-label',
          'yeni build',
          '--no-open',
          '-o',
          htmlOut,
          '--json-output',
          jsonOut,
        ]);

        expect(code, 0, reason: err.toString());
        expect(File(htmlOut).existsSync(), isTrue);
        expect(File(jsonOut).existsSync(), isTrue);
        expect(out.toString(), contains('25.0% faster'));
        expect(File(htmlOut).readAsStringSync(), contains('<html lang="tr">'));

        // Re-rendering saved comparison JSON via `report` works seamlessly.
        final reHtml = '${tempDir.path}/re_cmp.html';
        final reCode = await runner.run([
          'report',
          jsonOut,
          '--lang',
          'en',
          '--no-open',
          '-o',
          reHtml,
        ]);
        expect(reCode, 0);
        expect(File(reHtml).readAsStringSync(), contains('<html lang="en">'));
      },
    );
  });
}

final class _FakeAnalyzer implements ScreenRecordingAnalyzer {
  int _calls = 0;

  @override
  Future<ScreenRecordingAnalysis> analyze({
    required String videoPath,
    required double frameIntervalSeconds,
    required double maxDurationSeconds,
    required double expectedLaunchOffsetMs,
    int thumbnailWidth = 220,
  }) async {
    _calls++;
    // Sequential: first 2 measured filmstrip calls are Before (6000ms),
    // next 2 measured filmstrip calls are After (4600ms).
    final isAfter = _calls > 2;
    return ScreenRecordingAnalysis(
      visualTtfdMs: isAfter ? 4600 : 6000,
      launchStartOffsetMs: 300,
      filmstrip: const [
        FilmstripFrame(offsetMs: 0, jpegBase64: 'AAA='),
        FilmstripFrame(offsetMs: 500, jpegBase64: 'BBB='),
      ],
    );
  }
}

final class _RecordingAdbClient implements AdbClient {
  final List<String> installedApks = <String>[];
  final List<String> uninstalledPackages = <String>[];

  @override
  Future<List<AndroidDevice>> listDevices() async => const [
    AndroidDevice(serial: 'emu-1', state: 'device', model: 'Pixel 9a'),
  ];

  @override
  Future<ColdStartEnvironment> readDeviceEnvironment(
    String serial, {
    required ColdStartBuildMode buildMode,
    String? packageName,
    String? activityName,
    String? gitBranch,
    String? gitCommit,
    bool gitDirty = false,
  }) async => ColdStartEnvironment(
    deviceId: serial,
    deviceModel: 'Pixel 9a',
    buildMode: buildMode,
    packageName: packageName,
    activityName: activityName,
  );

  @override
  Future<void> installApk(
    String serial,
    String apkPath, {
    String? packageName,
    bool uninstallOnConflict = false,
  }) async {
    installedApks.add(apkPath);
  }

  @override
  Future<void> uninstallPackage(String serial, String packageName) async {
    uninstalledPackages.add(packageName);
  }

  @override
  Future<String?> resolveLauncherActivity(
    String serial,
    String packageName,
  ) async => '$packageName/.MainActivity';

  @override
  Future<void> forceStop(String serial, String packageName) async {}

  @override
  Future<void> pressHome(String serial) async {}

  @override
  Future<void> clearAppData(String serial, String packageName) async {}

  @override
  Future<void> clearLogcat(String serial) async {}

  @override
  Future<LogcatSession> startLogcat(String serial) async => _NoopLogcat();

  @override
  Future<ScreenRecordSession> startScreenRecord(
    String serial, {
    required int maxSeconds,
  }) async => _FakePullScreenRecord();

  @override
  Future<AmStartResult> startActivity(String serial, String component) async {
    final isAfter =
        installedApks.isNotEmpty && installedApks.last.contains('new');
    return AmStartResult(
      status: 'ok',
      launchState: 'COLD',
      totalTimeMs: isAfter ? 1500 : 2000,
      waitTimeMs: isAfter ? 1520 : 2020,
    );
  }
}

final class _NoopLogcat implements LogcatSession {
  final StreamController<String> _c = StreamController<String>.broadcast();
  @override
  Stream<String> get lines => _c.stream;
  @override
  Future<void> stop() async => _c.close();
}

final class _FakePullScreenRecord implements ScreenRecordSession {
  @override
  Future<bool> stopAndPull(String localOutputPath) async {
    File(localOutputPath).writeAsBytesSync(List<int>.filled(2048, 1));
    return true;
  }

  @override
  Future<void> abort() async {}
}
