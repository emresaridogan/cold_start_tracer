import 'dart:ffi';
import 'dart:io';

import 'process_start_probe.dart';

/// Reads the process start time of the current process; never throws.
ProcessStartInfo readProcessStartInfo() {
  try {
    if (Platform.isIOS || Platform.isMacOS) {
      return ProcessStartInfo(
        startTime: _darwinStartTime(),
        isPrewarmed: Platform.environment['ActivePrewarm'] == '1',
      );
    }
    if (Platform.isAndroid || Platform.isLinux) {
      return ProcessStartInfo(startTime: _linuxStartTime());
    }
  } on Object {
    // A metrics probe must never break app startup; report "unavailable" instead.
  }
  return const ProcessStartInfo();
}

/// Returns `starttime` (field 22, clock ticks since boot) from `/proc/<pid>/stat` content.
int parseProcStatStartTicks(String stat) {
  // The command name (field 2) may contain spaces, so split after its closing parenthesis.
  final fields = stat.substring(stat.lastIndexOf(')') + 2).split(' ');
  return int.parse(fields[22 - 3]);
}

DateTime? _darwinStartTime() {
  final libc = _Libc(DynamicLibrary.process());
  final sysctl = libc.lib.lookupFunction<
    Int32 Function(
      Pointer<Int32>,
      Uint32,
      Pointer<Uint8>,
      Pointer<Size>,
      Pointer<Void>,
      Size,
    ),
    int Function(
      Pointer<Int32>,
      int,
      Pointer<Uint8>,
      Pointer<Size>,
      Pointer<Void>,
      int,
    )
  >('sysctl');
  // Larger than sizeof(struct kinfo_proc) (648 bytes on 64-bit).
  const bufferSize = 1024;
  final mib = libc.alloc<Int32>(4 * sizeOf<Int32>());
  final buffer = libc.alloc<Uint8>(bufferSize);
  final length = libc.alloc<Size>(sizeOf<Size>());
  try {
    mib[0] = 1; // CTL_KERN
    mib[1] = 14; // KERN_PROC
    mib[2] = 1; // KERN_PROC_PID
    mib[3] = pid;
    length.value = bufferSize;
    if (sysctl(mib, 4, buffer, length, nullptr, 0) != 0) return null;
    // kinfo_proc.kp_proc.p_starttime is the first field: timeval { int64 tv_sec; int32 tv_usec; }.
    final seconds = buffer.cast<Int64>().value;
    final micros = buffer.cast<Int32>()[2];
    if (seconds <= 0) return null;
    return DateTime.fromMicrosecondsSinceEpoch(seconds * 1000000 + micros);
  } finally {
    libc
      ..free(mib)
      ..free(buffer)
      ..free(length);
  }
}

/// Returns the `sysconf` name constant for `_SC_CLK_TCK`.
///
/// Android's Bionic defines `_SC_CLK_TCK = 0x0006` (whereas `0x0002` is
/// `_SC_BC_DIM_MAX = 2048`), while Linux glibc/musl define `_SC_CLK_TCK = 2`.
int linuxScClkTck({required bool isAndroid}) => isAndroid ? 6 : 2;

DateTime? _linuxStartTime() {
  final startTicks = parseProcStatStartTicks(
    File('/proc/self/stat').readAsStringSync(),
  );
  final libc = _Libc(
    Platform.isAndroid
        ? DynamicLibrary.open('libc.so')
        : DynamicLibrary.process(),
  );
  final sysconf = libc.lib
      .lookupFunction<Long Function(Int32), int Function(int)>('sysconf');
  final clockGettime = libc.lib.lookupFunction<
    Int32 Function(Int32, Pointer<Long>),
    int Function(int, Pointer<Long>)
  >('clock_gettime');

  final scClkTck = linuxScClkTck(isAndroid: Platform.isAndroid);
  const clockBoottime = 7; // Same clock base as /proc starttime.
  final ticksPerSecond = sysconf(scClkTck);
  final timespec = libc.alloc<Long>(2 * sizeOf<Long>());
  try {
    if (clockGettime(clockBoottime, timespec) != 0) return null;
    final now = DateTime.now();
    final bootNowUs = timespec[0] * 1000000 + timespec[1] ~/ 1000;
    final startUs =
        startTicks * 1000000 ~/ (ticksPerSecond > 0 ? ticksPerSecond : 100);
    return now.subtract(Duration(microseconds: bootNowUs - startUs));
  } finally {
    libc.free(timespec);
  }
}

/// Minimal libc allocator so the package needs no `package:ffi` dependency.
final class _Libc {
  _Libc(this.lib)
    : _malloc = lib.lookupFunction<
        Pointer<Void> Function(Size),
        Pointer<Void> Function(int)
      >('malloc'),
      _free = lib.lookupFunction<
        Void Function(Pointer<Void>),
        void Function(Pointer<Void>)
      >('free');

  final DynamicLibrary lib;
  final Pointer<Void> Function(int) _malloc;
  final void Function(Pointer<Void>) _free;

  Pointer<T> alloc<T extends NativeType>(int bytes) {
    final pointer = _malloc(bytes);
    if (pointer == nullptr) throw StateError('malloc failed');
    return pointer.cast<T>();
  }

  void free(Pointer<NativeType> pointer) => _free(pointer.cast());
}
