import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../export/cold_start_benchmark_report.dart';

/// A connected Android device or emulator reported by `adb devices -l`.
final class AndroidDevice {
  /// Creates a device record.
  const AndroidDevice({
    required this.serial,
    required this.state,
    this.model,
    this.product,
  });

  /// ADB serial (e.g. `emulator-5554` or `3A191FDH2004YZ`).
  final String serial;

  /// Connection state (`device`, `offline`, `unauthorized`).
  final String state;

  /// Optional model reported by `adb devices -l`.
  final String? model;

  /// Optional product reported by `adb devices -l`.
  final String? product;

  /// Whether ADB can execute commands against this device.
  bool get isReady => state == 'device';

  @override
  String toString() =>
      model == null ? '$serial ($state)' : '$serial — $model ($state)';
}

/// Parsed output of `adb shell am start -W`.
final class AmStartResult {
  /// Creates an `am start -W` result.
  const AmStartResult({
    this.status,
    this.launchState,
    this.activity,
    this.totalTimeMs,
    this.waitTimeMs,
    this.error,
  });

  /// `Status` field (typically `ok`).
  final String? status;

  /// `LaunchState` field (`COLD`, `WARM`, `HOT`).
  final String? launchState;

  /// Resolved `Activity` component.
  final String? activity;

  /// `TotalTime` in milliseconds.
  final double? totalTimeMs;

  /// `WaitTime` in milliseconds.
  final double? waitTimeMs;

  /// Error line if `am start` failed.
  final String? error;

  /// Whether the launch succeeded.
  bool get isOk => error == null && (status == null || status == 'ok');
}

/// Active `adb logcat` streaming handle.
abstract interface class LogcatSession {
  /// Broadcast stream of decoded logcat lines.
  Stream<String> get lines;

  /// Terminates the underlying logcat process cleanly.
  Future<void> stop();
}

/// Active `adb shell screenrecord` handle.
abstract interface class ScreenRecordSession {
  /// Stops recording gracefully (SIGINT so MP4 moov atom flushes), pulls the
  /// video to [localOutputPath], and removes the temporary file on device.
  Future<bool> stopAndPull(String localOutputPath);

  /// Aborts recording and cleans up without pulling.
  Future<void> abort();
}

/// Abstraction over Android Debug Bridge (`adb`) for testability.
abstract interface class AdbClient {
  /// Lists all attached devices from `adb devices -l`.
  Future<List<AndroidDevice>> listDevices();

  /// Reads Android device hardware/OS properties via `getprop`.
  Future<ColdStartEnvironment> readDeviceEnvironment(
    String serial, {
    required ColdStartBuildMode buildMode,
    String? packageName,
    String? activityName,
    String? gitBranch,
    String? gitCommit,
    bool gitDirty = false,
  });

  /// Installs [apkPath] onto [serial] (`adb install -r -d`).
  ///
  /// When [uninstallOnConflict] is `true` and installation fails due to a
  /// signature/update conflict (`INSTALL_FAILED_UPDATE_INCOMPATIBLE`), this
  /// uninstalls [packageName] and retries installation automatically.
  Future<void> installApk(
    String serial,
    String apkPath, {
    String? packageName,
    bool uninstallOnConflict = false,
  });

  /// Uninstalls [packageName] from [serial] (ignores error if not installed).
  Future<void> uninstallPackage(String serial, String packageName);

  /// Resolves the default launcher component (`pkg/activity`) on-device.
  Future<String?> resolveLauncherActivity(String serial, String packageName);

  /// Force-stops [packageName] to guarantee a cold process launch.
  Future<void> forceStop(String serial, String packageName);

  /// Navigates the device to the Android Home screen.
  Future<void> pressHome(String serial);

  /// Clears app storage/cache (`pm clear`).
  Future<void> clearAppData(String serial, String packageName);

  /// Clears the device logcat ring buffer.
  Future<void> clearLogcat(String serial);

  /// Starts streaming `flutter` and `ActivityTaskManager` logcat lines.
  Future<LogcatSession> startLogcat(String serial);

  /// Starts an on-device `screenrecord` session up to [maxSeconds].
  Future<ScreenRecordSession> startScreenRecord(
    String serial, {
    required int maxSeconds,
  });

  /// Launches [component] (`package/activity`) with `am start -W`.
  Future<AmStartResult> startActivity(String serial, String component);
}

/// Exception thrown when an ADB command fails or `adb` is missing.
final class AdbException implements Exception {
  /// Creates an ADB exception.
  const AdbException(this.message);

  /// Error detail.
  final String message;

  @override
  String toString() => message;
}

/// Real [AdbClient] backed by the `adb` command-line executable.
final class ProcessAdbClient implements AdbClient {
  /// Creates a process-backed ADB client.
  ProcessAdbClient({String? adbExecutable})
    : _adbExecutable = adbExecutable ?? _findAdbExecutable();

  final String _adbExecutable;

  static String _findAdbExecutable() {
    final env = Platform.environment;
    final sdkRoot = env['ANDROID_HOME'] ?? env['ANDROID_SDK_ROOT'];
    if (sdkRoot != null && sdkRoot.isNotEmpty) {
      final candidate =
          '$sdkRoot${Platform.pathSeparator}platform-tools'
          '${Platform.pathSeparator}${Platform.isWindows ? 'adb.exe' : 'adb'}';
      if (File(candidate).existsSync()) return candidate;
    }
    return 'adb';
  }

  Future<ProcessResult> _run(
    List<String> args, {
    bool throwOnError = true,
  }) async {
    ProcessResult result;
    try {
      result = await Process.run(_adbExecutable, args);
    } on ProcessException catch (e) {
      throw AdbException(
        'Failed to run "$_adbExecutable": ${e.message}. '
        'Ensure Android platform-tools (adb) is installed and on PATH.',
      );
    }
    if (throwOnError && result.exitCode != 0) {
      final stderr = result.stderr.toString().trim();
      final stdout = result.stdout.toString().trim();
      final detail = stderr.isNotEmpty ? stderr : stdout;
      throw AdbException(
        'adb ${args.join(' ')} failed (exit ${result.exitCode}): $detail',
      );
    }
    return result;
  }

  @override
  Future<List<AndroidDevice>> listDevices() async {
    final result = await _run(const <String>['devices', '-l']);
    return parseAdbDevicesOutput(result.stdout.toString());
  }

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
    final result = await _run(<String>[
      '-s',
      serial,
      'shell',
      'getprop',
    ], throwOnError: false);
    final props =
        result.exitCode == 0
            ? parseAdbGetpropOutput(result.stdout.toString())
            : const <String, String>{};
    return buildEnvironmentFromProps(
      serial: serial,
      props: props,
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
  }) async {
    final res = await _run(<String>[
      '-s',
      serial,
      'install',
      '-r',
      '-d',
      apkPath,
    ], throwOnError: false);
    if (res.exitCode == 0) return;

    final combined = '${res.stdout}\n${res.stderr}';
    if (uninstallOnConflict &&
        packageName != null &&
        packageName.isNotEmpty &&
        (combined.contains('INSTALL_FAILED_UPDATE_INCOMPATIBLE') ||
            combined.contains('INSTALL_FAILED_VERSION_DOWNGRADE') ||
            combined.contains('signatures do not match'))) {
      await uninstallPackage(serial, packageName);
      await _run(<String>['-s', serial, 'install', '-r', apkPath]);
      return;
    }
    throw AdbException(
      'adb -s $serial install -r -d $apkPath failed '
      '(exit ${res.exitCode}): ${combined.trim()}',
    );
  }

  @override
  Future<void> uninstallPackage(String serial, String packageName) async {
    await _run(<String>[
      '-s',
      serial,
      'uninstall',
      packageName,
    ], throwOnError: false);
  }

  @override
  Future<String?> resolveLauncherActivity(
    String serial,
    String packageName,
  ) async {
    final result = await _run(<String>[
      '-s',
      serial,
      'shell',
      'cmd',
      'package',
      'resolve-activity',
      '--brief',
      packageName,
    ], throwOnError: false);
    if (result.exitCode != 0) return null;
    return parseResolvedActivityOutput(result.stdout.toString());
  }

  @override
  Future<void> forceStop(String serial, String packageName) async {
    await _run(<String>[
      '-s',
      serial,
      'shell',
      'am',
      'force-stop',
      packageName,
    ]);
  }

  @override
  Future<void> pressHome(String serial) async {
    await _run(<String>[
      '-s',
      serial,
      'shell',
      'input',
      'keyevent',
      'KEYCODE_HOME',
    ], throwOnError: false);
  }

  @override
  Future<void> clearAppData(String serial, String packageName) async {
    await _run(<String>['-s', serial, 'shell', 'pm', 'clear', packageName]);
  }

  @override
  Future<void> clearLogcat(String serial) async {
    await _run(<String>['-s', serial, 'logcat', '-c'], throwOnError: false);
  }

  @override
  Future<LogcatSession> startLogcat(String serial) async {
    final process = await Process.start(_adbExecutable, <String>[
      '-s',
      serial,
      'logcat',
      '-v',
      'tag',
      '-s',
      'flutter:V',
      'ActivityTaskManager:I',
      'ActivityManager:I',
    ]);
    return _ProcessLogcatSession(process);
  }

  @override
  Future<ScreenRecordSession> startScreenRecord(
    String serial, {
    required int maxSeconds,
  }) async {
    const remotePath = '/data/local/tmp/cst_record.mp4';
    await _run(<String>[
      '-s',
      serial,
      'shell',
      'rm',
      '-f',
      remotePath,
    ], throwOnError: false);

    final clampedSec = maxSeconds.clamp(2, 180);
    final process = await Process.start(_adbExecutable, <String>[
      '-s',
      serial,
      'shell',
      'screenrecord',
      '--time-limit',
      '$clampedSec',
      '--bit-rate',
      '4000000',
      remotePath,
    ]);
    return _ProcessScreenRecordSession(
      adbExecutable: _adbExecutable,
      serial: serial,
      remotePath: remotePath,
      process: process,
    );
  }

  @override
  Future<AmStartResult> startActivity(String serial, String component) async {
    final result = await _run(<String>[
      '-s',
      serial,
      'shell',
      'am',
      'start',
      '-W',
      '-n',
      component,
    ], throwOnError: false);
    final combined = '${result.stdout}\n${result.stderr}';
    final parsed = parseAmStartOutput(combined);
    if (result.exitCode != 0 && parsed.error == null) {
      return AmStartResult(
        status: parsed.status,
        launchState: parsed.launchState,
        activity: parsed.activity,
        totalTimeMs: parsed.totalTimeMs,
        waitTimeMs: parsed.waitTimeMs,
        error:
            combined.trim().isEmpty
                ? 'am start exited with code ${result.exitCode}'
                : combined.trim(),
      );
    }
    return parsed;
  }
}

final class _ProcessLogcatSession implements LogcatSession {
  _ProcessLogcatSession(this._process) {
    _sub = _process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .listen(
          (line) {
            if (!_controller.isClosed) _controller.add(line);
          },
          onError: (_) {},
          onDone: () {
            if (!_controller.isClosed) unawaited(_controller.close());
          },
        );
    // Drain stderr so the subprocess never blocks on a full pipe.
    _stderrSub = _process.stderr.listen((_) {}, onError: (_) {});
  }

  final Process _process;
  final StreamController<String> _controller =
      StreamController<String>.broadcast();
  late final StreamSubscription<String> _sub;
  late final StreamSubscription<List<int>> _stderrSub;
  bool _stopped = false;

  @override
  Stream<String> get lines => _controller.stream;

  @override
  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    _process.kill();
    await _sub.cancel();
    await _stderrSub.cancel();
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }
}

final class _ProcessScreenRecordSession implements ScreenRecordSession {
  _ProcessScreenRecordSession({
    required this.adbExecutable,
    required this.serial,
    required this.remotePath,
    required this.process,
  }) {
    _stdoutSub = process.stdout.listen((_) {}, onError: (_) {});
    _stderrSub = process.stderr.listen((_) {}, onError: (_) {});
  }

  final String adbExecutable;
  final String serial;
  final String remotePath;
  final Process process;
  late final StreamSubscription<List<int>> _stdoutSub;
  late final StreamSubscription<List<int>> _stderrSub;
  bool _finished = false;

  Future<void> _stopRecordingOnDevice() async {
    if (_finished) return;
    _finished = true;
    // Send SIGINT on-device so Android screenrecord flushes the MP4 moov atom.
    await Process.run(adbExecutable, <String>[
      '-s',
      serial,
      'shell',
      'pkill -2 screenrecord || killall -2 screenrecord || true',
    ]);
    try {
      await process.exitCode.timeout(const Duration(seconds: 4));
    } on TimeoutException {
      process.kill();
    }
    await _stdoutSub.cancel();
    await _stderrSub.cancel();
    // Brief pause for device filesystem flush before pulling MP4.
    await Future<void>.delayed(const Duration(milliseconds: 350));
  }

  Future<void> _cleanupRemote() async {
    await Process.run(adbExecutable, <String>[
      '-s',
      serial,
      'shell',
      'rm',
      '-f',
      remotePath,
    ]);
  }

  @override
  Future<bool> stopAndPull(String localOutputPath) async {
    await _stopRecordingOnDevice();
    try {
      final pull = await Process.run(adbExecutable, <String>[
        '-s',
        serial,
        'pull',
        remotePath,
        localOutputPath,
      ]);
      final file = File(localOutputPath);
      return pull.exitCode == 0 &&
          file.existsSync() &&
          file.lengthSync() > 1024;
    } finally {
      await _cleanupRemote();
    }
  }

  @override
  Future<void> abort() async {
    await _stopRecordingOnDevice();
    await _cleanupRemote();
  }
}

/// Parses `adb devices -l` output into [AndroidDevice] entries.
List<AndroidDevice> parseAdbDevicesOutput(String output) {
  final devices = <AndroidDevice>[];
  for (final rawLine in const LineSplitter().convert(output)) {
    final line = rawLine.trim();
    if (line.isEmpty ||
        line.startsWith('List of devices') ||
        line.startsWith('* daemon')) {
      continue;
    }
    final parts = line.split(RegExp(r'\s+'));
    if (parts.length < 2) continue;
    final serial = parts[0];
    final state = parts[1];
    String? model;
    String? product;
    for (final token in parts.skip(2)) {
      if (token.startsWith('model:')) {
        model = token.substring('model:'.length).replaceAll('_', ' ');
      } else if (token.startsWith('product:')) {
        product = token.substring('product:'.length);
      }
    }
    devices.add(
      AndroidDevice(
        serial: serial,
        state: state,
        model: model,
        product: product,
      ),
    );
  }
  return devices;
}

/// Parses `adb shell getprop` `[key]: [value]` lines into a map.
Map<String, String> parseAdbGetpropOutput(String output) {
  final props = <String, String>{};
  final pattern = RegExp(r'^\[([^\]]+)\]:\s*\[(.*)\]$');
  for (final rawLine in const LineSplitter().convert(output)) {
    final match = pattern.firstMatch(rawLine.trim());
    if (match != null) {
      props[match.group(1)!] = match.group(2)!;
    }
  }
  return props;
}

/// Builds a [ColdStartEnvironment] from parsed `getprop` entries.
ColdStartEnvironment buildEnvironmentFromProps({
  required String serial,
  required Map<String, String> props,
  required ColdStartBuildMode buildMode,
  String? packageName,
  String? activityName,
  String? gitBranch,
  String? gitCommit,
  bool gitDirty = false,
}) {
  final qemu = props['ro.kernel.qemu'] == '1';
  final hardware = (props['ro.hardware'] ?? '').toLowerCase();
  final characteristics =
      (props['ro.build.characteristics'] ?? '').toLowerCase();
  final model = props['ro.product.model']?.trim();
  final isEmulator =
      qemu ||
      serial.startsWith('emulator-') ||
      hardware.contains('ranchu') ||
      hardware.contains('goldfish') ||
      characteristics.contains('emulator') ||
      (model != null && model.toLowerCase().contains('sdk_gphone'));

  return ColdStartEnvironment(
    platform: 'android',
    deviceId: serial,
    deviceManufacturer: _nonEmpty(props['ro.product.manufacturer']),
    deviceModel: _nonEmpty(model),
    osVersion: _nonEmpty(props['ro.build.version.release']),
    apiLevel: int.tryParse(props['ro.build.version.sdk'] ?? ''),
    abi: _nonEmpty(props['ro.product.cpu.abi']),
    isEmulator: isEmulator,
    buildMode: buildMode,
    packageName: packageName,
    activityName: activityName,
    gitBranch: gitBranch,
    gitCommit: gitCommit,
    gitDirty: gitDirty,
  );
}

/// Parses `adb shell am start -W` stdout/stderr.
AmStartResult parseAmStartOutput(String output) {
  String? status;
  String? launchState;
  String? activity;
  double? totalTimeMs;
  double? waitTimeMs;
  String? error;

  for (final rawLine in const LineSplitter().convert(output)) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;
    if (line.startsWith('Error:') || line.startsWith('Error type')) {
      error = error == null ? line : '$error; $line';
    } else if (line.startsWith('Status:')) {
      status = line.substring('Status:'.length).trim();
    } else if (line.startsWith('LaunchState:')) {
      launchState = line.substring('LaunchState:'.length).trim();
    } else if (line.startsWith('Activity:')) {
      activity = line.substring('Activity:'.length).trim();
    } else if (line.startsWith('TotalTime:')) {
      totalTimeMs = double.tryParse(line.substring('TotalTime:'.length).trim());
    } else if (line.startsWith('WaitTime:')) {
      waitTimeMs = double.tryParse(line.substring('WaitTime:'.length).trim());
    }
  }

  return AmStartResult(
    status: status,
    launchState: launchState,
    activity: activity,
    totalTimeMs: totalTimeMs,
    waitTimeMs: waitTimeMs,
    error: error,
  );
}

/// Parses `adb shell cmd package resolve-activity --brief <pkg>` output.
String? parseResolvedActivityOutput(String output) {
  final lines =
      const LineSplitter()
          .convert(output)
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
  for (var i = lines.length - 1; i >= 0; i--) {
    final line = lines[i];
    if (line.contains('/') && !line.contains(' ') && !line.startsWith('No ')) {
      return line;
    }
  }
  return null;
}

/// Parses an Android `ActivityTaskManager` / `ActivityManager` `Displayed` log
/// line (Android's native OS TTID) and returns the duration in milliseconds.
///
/// Examples:
/// - `Displayed com.example.app/.MainActivity: +612ms`
/// - `Displayed com.example.app/.MainActivity for user 0: +1s234ms`
double? parseDisplayedLine(String line, {String? packageName}) {
  if (!line.contains('Displayed ')) return null;
  if (packageName != null &&
      packageName.isNotEmpty &&
      !line.contains(packageName)) {
    return null;
  }
  final match = RegExp(
    r'Displayed\s+\S+.*?:\s*\+(?:(\d+)s)?(\d+)ms',
  ).firstMatch(line);
  if (match == null) return null;
  final seconds = int.tryParse(match.group(1) ?? '0') ?? 0;
  final millis = int.tryParse(match.group(2) ?? '0') ?? 0;
  return (seconds * 1000 + millis).toDouble();
}

/// Parses an Android `ActivityTaskManager` / `ActivityManager` `Fully drawn`
/// log line (Android's native OS TTFD, logged when `reportFullyDrawn()` is
/// called) and returns the duration in milliseconds.
///
/// Examples:
/// - `Fully drawn com.example.app/.MainActivity: +845ms`
/// - `Fully drawn com.example.app/.MainActivity for user 0: +1s234ms`
double? parseFullyDrawnLine(String line, {String? packageName}) {
  if (!line.contains('Fully drawn ')) return null;
  if (packageName != null &&
      packageName.isNotEmpty &&
      !line.contains(packageName)) {
    return null;
  }
  final match = RegExp(
    r'Fully drawn\s+\S+.*?:\s*\+(?:(\d+)s)?(\d+)ms',
  ).firstMatch(line);
  if (match == null) return null;
  final seconds = int.tryParse(match.group(1) ?? '0') ?? 0;
  final millis = int.tryParse(match.group(2) ?? '0') ?? 0;
  return (seconds * 1000 + millis).toDouble();
}

String? _nonEmpty(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}
