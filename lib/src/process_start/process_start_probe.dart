import 'process_start_reader_unsupported.dart'
    if (dart.library.ffi) 'process_start_reader_ffi.dart';

/// Snapshot of when the operating system created the current process.
final class ProcessStartInfo {
  /// Creates a process start snapshot.
  const ProcessStartInfo({this.startTime, this.isPrewarmed = false});

  /// Wall-clock process creation time, or `null` when the platform does not expose it.
  final DateTime? startTime;

  /// Whether iOS prewarmed the process before the user launched the app.
  final bool isPrewarmed;
}

/// Reads [ProcessStartInfo] from the host platform.
abstract interface class ProcessStartProbe {
  /// Returns the current process start snapshot; must never throw.
  ProcessStartInfo read();
}

/// Pure Dart [ProcessStartProbe] with no native plugin code.
///
/// * iOS / macOS: `sysctl(KERN_PROC_PID)` via `dart:ffi` (µs precision) and
///   `ActivePrewarm` detection.
/// * Android / Linux: `/proc/self/stat` and `CLOCK_BOOTTIME` (10 ms precision).
/// * Web / Windows: unavailable (`startTime == null`).
final class PlatformProcessStartProbe implements ProcessStartProbe {
  /// Creates the platform probe.
  const PlatformProcessStartProbe();

  @override
  ProcessStartInfo read() => readProcessStartInfo();
}
