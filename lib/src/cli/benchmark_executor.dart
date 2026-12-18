import 'dart:async';
import 'dart:io';

import '../core/cold_start_report.dart';
import '../export/cold_start_benchmark_report.dart';
import '../export/cold_start_json_exporter.dart';
import 'android_adb.dart';
import 'cli_args.dart';
import 'cli_log_protocol.dart';
import 'screen_recording_analyzer.dart';

/// Callback invoked after each warmup or measured launch completes.
typedef RunProgressCallback =
    void Function(
      ColdStartRunEntry entry,
      ColdStartBenchmarkMode currentMode,
      int totalPlannedLaunches,
      int completedLaunches,
    );

/// Outcome of a single measured or warmup launch.
final class SingleLaunchOutcome {
  /// Creates a single launch outcome.
  const SingleLaunchOutcome({required this.entry, this.detectedMode});

  /// Captured run entry (including optional filmstrip and Visual TTFD).
  final ColdStartRunEntry entry;

  /// Mode detected during this launch when `requestedMode == CliRunMode.auto`.
  final ColdStartBenchmarkMode? detectedMode;
}

/// Executes warmup and measured Android cold start launches via [AdbClient].
final class BenchmarkExecutor {
  /// Creates an executor.
  BenchmarkExecutor({
    required this.adb,
    ScreenRecordingAnalyzer? screenAnalyzer,
    this.settleDelay = const Duration(milliseconds: 500),
    this.basicDetectGrace = const Duration(milliseconds: 3000),
    this.preRecordDelay = const Duration(milliseconds: 350),
    this.postRecordBuffer = const Duration(milliseconds: 1200),
  }) : _screenAnalyzer = screenAnalyzer ?? NativeScreenRecordingAnalyzer();

  /// ADB client used to control the target Android device.
  final AdbClient adb;

  final ScreenRecordingAnalyzer _screenAnalyzer;

  /// Pause after `am force-stop` / `KEYCODE_HOME` to let Android settle.
  final Duration settleDelay;

  /// Grace period after `am start -W` to detect `[COLD_START_TRACER:START]`
  /// in [CliRunMode.auto] before falling back to basic OS mode.
  final Duration basicDetectGrace;

  /// Brief warm-up delay after starting `screenrecord` so Home baseline frames
  /// are captured before `am start -W`.
  final Duration preRecordDelay;

  /// Extra tail buffer added to screen recording wait so the MP4 covers the
  /// full `recordSeconds` window even after encoder spin-up delay.
  final Duration postRecordBuffer;

  LogcatSession? _activeLogcat;
  ScreenRecordSession? _activeScreenRecord;
  bool _cancelled = false;

  /// Stops any active logcat/screenrecord stream and prevents further launches.
  Future<void> cancel() async {
    _cancelled = true;
    final logcat = _activeLogcat;
    _activeLogcat = null;
    if (logcat != null) {
      await logcat.stop();
    }
    final rec = _activeScreenRecord;
    _activeScreenRecord = null;
    if (rec != null) {
      await rec.abort();
    }
  }

  /// Runs [warmup] discarded launches followed by [runs] measured launches.
  Future<ColdStartBenchmarkReport> execute({
    required String deviceId,
    required String packageName,
    required String componentName,
    required ColdStartEnvironment environment,
    required CliRunMode requestedMode,
    required CliWaitFor waitFor,
    required int runs,
    required int warmup,
    required Duration ttfdTimeout,
    required Duration timeout,
    required bool clearData,
    bool captureFilmstrip = false,
    double recordSeconds = 8.0,
    double frameIntervalSeconds = 0.5,
    RunProgressCallback? onRunCompleted,
  }) async {
    final entries = <ColdStartRunEntry>[];
    final totalPlanned = warmup + runs;
    var completed = 0;

    // Auto mode locks onto full or basic after the first successful detection
    // so subsequent runs do not spend the detection grace period repeatedly.
    ColdStartBenchmarkMode? lockedMode = switch (requestedMode) {
      CliRunMode.full => ColdStartBenchmarkMode.full,
      CliRunMode.basic => ColdStartBenchmarkMode.basic,
      CliRunMode.auto => null,
    };

    Future<void> runOne({required int index, required bool isWarmup}) async {
      if (_cancelled) return;
      final outcome = await executeSingleLaunch(
        deviceId: deviceId,
        packageName: packageName,
        componentName: componentName,
        index: index,
        isWarmup: isWarmup,
        requestedMode: requestedMode,
        lockedMode: lockedMode,
        waitFor: waitFor,
        ttfdTimeout: ttfdTimeout,
        timeout: timeout,
        clearData: clearData,
        captureFilmstrip: captureFilmstrip && !isWarmup,
        recordSeconds: recordSeconds,
        frameIntervalSeconds: frameIntervalSeconds,
      );
      if (lockedMode == null && outcome.detectedMode != null) {
        lockedMode = outcome.detectedMode;
      }
      entries.add(outcome.entry);
      completed++;
      onRunCompleted?.call(
        outcome.entry,
        lockedMode ?? outcome.detectedMode ?? ColdStartBenchmarkMode.basic,
        totalPlanned,
        completed,
      );
    }

    for (var w = 1; w <= warmup; w++) {
      await runOne(index: w, isWarmup: true);
    }
    for (var r = 1; r <= runs; r++) {
      await runOne(index: r, isWarmup: false);
    }

    final finalMode =
        lockedMode ??
        (entries.any((e) => e.report != null)
            ? ColdStartBenchmarkMode.full
            : ColdStartBenchmarkMode.basic);

    return ColdStartBenchmarkReport(
      generatedAtIso: DateTime.now().toUtc().toIso8601String(),
      mode: finalMode,
      environment: environment,
      requestedRuns: runs,
      requestedWarmup: warmup,
      runs: List<ColdStartRunEntry>.unmodifiable(entries),
    );
  }

  /// Executes one cold launch and optionally captures screen recording + Visual TTFD.
  Future<SingleLaunchOutcome> executeSingleLaunch({
    required String deviceId,
    required String packageName,
    required String componentName,
    required int index,
    required bool isWarmup,
    required CliRunMode requestedMode,
    required ColdStartBenchmarkMode? lockedMode,
    required CliWaitFor waitFor,
    required Duration ttfdTimeout,
    required Duration timeout,
    required bool clearData,
    bool captureFilmstrip = false,
    double recordSeconds = 8.0,
    double frameIntervalSeconds = 0.5,
  }) async {
    await adb.forceStop(deviceId, packageName);
    if (clearData) {
      await adb.clearAppData(deviceId, packageName);
    }
    if (captureFilmstrip) {
      await adb.pressHome(deviceId);
    }
    if (settleDelay > Duration.zero) {
      await Future<void>.delayed(settleDelay);
    }
    if (_cancelled) {
      return SingleLaunchOutcome(
        entry: ColdStartRunEntry(
          index: index,
          isWarmup: isWarmup,
          error: 'Cancelled',
        ),
      );
    }

    await adb.clearLogcat(deviceId);
    final logcat = await adb.startLogcat(deviceId);
    _activeLogcat = logcat;

    final parser = CliLogParser();
    final startCompleter = Completer<void>();
    final ttidCompleter = Completer<ColdStartReport>();
    final ttfdCompleter = Completer<ColdStartReport>();
    final osFullyDrawnCompleter = Completer<double>();

    ColdStartReport? ttidReport;
    ColdStartReport? ttfdReport;
    double? displayedMs;
    double? fullyDrawnMs;
    String? decodeError;

    final subscription = logcat.lines.listen((line) {
      final displayed = parseDisplayedLine(line, packageName: packageName);
      if (displayed != null && displayedMs == null) {
        displayedMs = displayed;
      }

      final fullyDrawn = parseFullyDrawnLine(line, packageName: packageName);
      if (fullyDrawn != null && fullyDrawnMs == null) {
        fullyDrawnMs = fullyDrawn;
        if (!osFullyDrawnCompleter.isCompleted) {
          osFullyDrawnCompleter.complete(fullyDrawn);
        }
      }

      final decoded = parser.feedLine(line);
      if (parser.hasSeenStart && !startCompleter.isCompleted) {
        startCompleter.complete();
      }
      if (decoded == null) return;

      try {
        final report = const ColdStartJsonExporter().fromJsonString(
          decoded.jsonPayload,
        );
        if (decoded.event == CliReportEvent.ttid) {
          ttidReport = report;
          if (!ttidCompleter.isCompleted) ttidCompleter.complete(report);
        } else if (decoded.event == CliReportEvent.ttfd) {
          ttfdReport = report;
          if (!ttfdCompleter.isCompleted) ttfdCompleter.complete(report);
        }
      } on FormatException catch (e) {
        decodeError = 'Malformed tracer payload: ${e.message}';
      }
    });

    ScreenRecordSession? screenRec;
    final recordWatch = Stopwatch();
    var launchOffsetMs = 0.0;

    try {
      if (captureFilmstrip) {
        screenRec = await adb.startScreenRecord(
          deviceId,
          maxSeconds: recordSeconds.ceil() + 4,
        );
        _activeScreenRecord = screenRec;
        recordWatch.start();
        if (preRecordDelay > Duration.zero) {
          await Future<void>.delayed(preRecordDelay);
        }
        launchOffsetMs = recordWatch.elapsedMilliseconds.toDouble();
      }

      final launchWatch = Stopwatch()..start();
      final amResult = await adb.startActivity(deviceId, componentName);
      if (!amResult.isOk) {
        return SingleLaunchOutcome(
          entry: ColdStartRunEntry(
            index: index,
            isWarmup: isWarmup,
            launchState: amResult.launchState,
            osTotalTimeMs: amResult.totalTimeMs,
            osWaitTimeMs: amResult.waitTimeMs,
            osDisplayedMs: displayedMs,
            error: amResult.error ?? 'Failed to launch $componentName',
          ),
        );
      }

      // Resolve effective mode (basic vs full).
      ColdStartBenchmarkMode activeMode;
      if (lockedMode != null) {
        activeMode = lockedMode;
      } else if (requestedMode == CliRunMode.basic) {
        activeMode = ColdStartBenchmarkMode.basic;
      } else if (requestedMode == CliRunMode.full) {
        activeMode = ColdStartBenchmarkMode.full;
      } else {
        if (!parser.hasSeenStart && basicDetectGrace > Duration.zero) {
          try {
            await startCompleter.future.timeout(basicDetectGrace);
          } on TimeoutException {
            // No tracer marker observed; fall back to basic OS timing.
          }
        }
        activeMode =
            parser.hasSeenStart
                ? ColdStartBenchmarkMode.full
                : ColdStartBenchmarkMode.basic;
      }

      ColdStartReport? captured;
      String? waitError;

      if (activeMode == ColdStartBenchmarkMode.basic) {
        if (waitFor == CliWaitFor.ttfd && fullyDrawnMs == null) {
          final left = timeout - launchWatch.elapsed;
          if (left > Duration.zero) {
            try {
              await osFullyDrawnCompleter.future.timeout(left);
            } on TimeoutException {
              // App did not call Android reportFullyDrawn() within timeout.
            }
          }
        }
      } else {
        // Full mode: await TTID/TTFD according to waitFor policy.
        Duration remaining() {
          final left = timeout - launchWatch.elapsed;
          return left > Duration.zero ? left : Duration.zero;
        }

        switch (waitFor) {
          case CliWaitFor.ttid:
            if (ttidReport != null) {
              captured = ttidReport;
            } else if (ttfdReport != null) {
              captured = ttfdReport;
            } else {
              try {
                captured = await Future.any<ColdStartReport>(
                  <Future<ColdStartReport>>[
                    ttidCompleter.future,
                    ttfdCompleter.future,
                  ],
                ).timeout(remaining());
              } on TimeoutException {
                waitError =
                    'Timed out after ${timeout.inSeconds}s waiting for TTID.';
              }
            }
          case CliWaitFor.ttfd:
            if (ttfdReport != null) {
              captured = ttfdReport;
            } else {
              try {
                captured = await ttfdCompleter.future.timeout(remaining());
              } on TimeoutException {
                captured = ttidReport;
                waitError =
                    'Timed out after ${timeout.inSeconds}s waiting for TTFD.';
              }
            }
          case CliWaitFor.auto:
            if (ttfdReport != null) {
              captured = ttfdReport;
            } else {
              if (ttidReport == null) {
                try {
                  await Future.any<ColdStartReport>(<Future<ColdStartReport>>[
                    ttidCompleter.future,
                    ttfdCompleter.future,
                  ]).timeout(remaining());
                } on TimeoutException {
                  waitError =
                      'Timed out after ${timeout.inSeconds}s waiting for ColdStartTracer report.';
                }
              }
              if (ttfdReport == null && ttidReport != null) {
                final left = remaining();
                final waitWindow = ttfdTimeout < left ? ttfdTimeout : left;
                if (waitWindow > Duration.zero) {
                  try {
                    await ttfdCompleter.future.timeout(waitWindow);
                  } on TimeoutException {
                    // App only recorded TTID (no TtfdBoundary); TTID snapshot is valid.
                  }
                }
              }
              captured = ttfdReport ?? ttidReport;
            }
        }
      }

      // If screen recording is active, wait until the configured recordSeconds
      // window (+ tail buffer) has elapsed after launch, then pull & analyze.
      ScreenRecordingAnalysis analysis = const ScreenRecordingAnalysis();
      if (screenRec != null && !_cancelled) {
        final targetDurationMs =
            (launchOffsetMs +
                    recordSeconds * 1000.0 +
                    postRecordBuffer.inMilliseconds)
                .round();
        final remainingRecordMs =
            targetDurationMs - recordWatch.elapsedMilliseconds;
        if (remainingRecordMs > 0) {
          await Future<void>.delayed(Duration(milliseconds: remainingRecordMs));
        }

        final tempDir = Directory.systemTemp.createTempSync('cst_vid_');
        final localMp4 = '${tempDir.path}${Platform.pathSeparator}launch.mp4';
        try {
          final pulled = await screenRec.stopAndPull(localMp4);
          _activeScreenRecord = null;
          screenRec = null;
          if (pulled) {
            analysis = await _screenAnalyzer.analyze(
              videoPath: localMp4,
              frameIntervalSeconds: frameIntervalSeconds,
              maxDurationSeconds: recordSeconds,
              expectedLaunchOffsetMs: launchOffsetMs,
            );
          }
        } finally {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        }
      }

      return SingleLaunchOutcome(
        detectedMode: activeMode,
        entry: ColdStartRunEntry(
          index: index,
          isWarmup: isWarmup,
          launchState: amResult.launchState,
          osTotalTimeMs: amResult.totalTimeMs,
          osWaitTimeMs: amResult.waitTimeMs,
          osDisplayedMs: displayedMs,
          osFullyDrawnMs: fullyDrawnMs,
          visualTtfdMs: analysis.visualTtfdMs,
          filmstrip: analysis.filmstrip,
          report: captured,
          error:
              decodeError ??
              (activeMode == ColdStartBenchmarkMode.full && captured == null
                  ? waitError
                  : null),
        ),
      );
    } finally {
      await subscription.cancel();
      await logcat.stop();
      if (identical(_activeLogcat, logcat)) {
        _activeLogcat = null;
      }
      if (screenRec != null) {
        await screenRec.abort();
        if (identical(_activeScreenRecord, screenRec)) {
          _activeScreenRecord = null;
        }
      }
    }
  }
}
