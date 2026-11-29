import 'process_start_probe.dart';

/// Platforms without `dart:ffi` (web) cannot read the process start.
ProcessStartInfo readProcessStartInfo() => const ProcessStartInfo();
