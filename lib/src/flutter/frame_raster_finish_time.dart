import 'dart:ui' show FramePhase, FrameTiming;

/// Wall-clock time at which the engine finished rasterizing [timing]'s frame.
DateTime rasterFinishTime(FrameTiming timing) {
  final micros = timing.timestampInMicroseconds(
    FramePhase.rasterFinishWallTime,
  );
  return micros > 0
      ? DateTime.fromMicrosecondsSinceEpoch(micros)
      : DateTime.now();
}
