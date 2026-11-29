import 'dart:async';
import 'dart:ui' show FrameTiming, PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../core/cold_start_tracer.dart';
import '../core/tracer_limits.dart';
import 'frame_raster_finish_time.dart';

/// Controls screen-level TTFD (Time to Full Display) lifecycle signaling.
///
/// TTFD is recorded at the engine's raster-finish time of the frame that shows
/// the full content, not when the frame was built. Create it after
/// `WidgetsFlutterBinding.ensureInitialized()` (e.g. in `initState`).
final class TtfdController extends ChangeNotifier {
  /// Creates a controller; [rasterTimingTimeout] bounds the wait for engine
  /// frame timings before falling back to the frame build time.
  TtfdController({
    required ColdStartTracer tracer,
    Duration rasterTimingTimeout = TracerLimits.rasterTimingTimeout,
  }) : _tracer = tracer,
       _rasterTimingTimeout = rasterTimingTimeout {
    _listenToFrameTimings();
  }

  final ColdStartTracer _tracer;
  final Duration _rasterTimingTimeout;
  bool _isTtfdRecorded = false;
  bool _isAwaitingRaster = false;
  bool _isListening = false;
  int? _targetFrameNumber;
  String? _pendingSpanName;
  Timer? _fallbackTimer;
  double? _ttfdMs;
  bool _isDisposed = false;

  /// Whether TTFD has been recorded.
  bool get isReady => _isTtfdRecorded;

  /// Recorded TTFD relative to the session start.
  double? get ttfdMs => _ttfdMs;

  /// Records TTFD at the raster end of the next presented frame.
  ///
  /// Call it once the full content is on screen (e.g. right after `setState`
  /// with loaded data). When called from a post-frame callback, the current
  /// frame is used.
  void markReady({String? spanName}) {
    if (_isDisposed || _isTtfdRecorded || _isAwaitingRaster) return;
    _isAwaitingRaster = true;
    _pendingSpanName = spanName;
    _listenToFrameTimings();
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.postFrameCallbacks) {
      _awaitCurrentFrameRaster();
    } else {
      binding
        ..addPostFrameCallback((_) => _awaitCurrentFrameRaster())
        ..ensureVisualUpdate();
    }
  }

  /// Clears state so TTFD can be measured again.
  void reset() {
    if (_isDisposed) return;
    _clearPending();
    final hadValue = _isTtfdRecorded || _ttfdMs != null;
    _isTtfdRecorded = false;
    _ttfdMs = null;
    _listenToFrameTimings();
    if (hadValue) notifyListeners();
  }

  @override
  void dispose() {
    _clearPending();
    _stopListeningToFrameTimings();
    _isDisposed = true;
    super.dispose();
  }

  void _awaitCurrentFrameRaster() {
    if (_isDisposed || !_isAwaitingRaster) return;
    _targetFrameNumber = PlatformDispatcher.instance.frameData.frameNumber;
    final frameBuiltAt = DateTime.now();
    _fallbackTimer = Timer(
      _rasterTimingTimeout,
      () => _recordTtfd(frameBuiltAt),
    );
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    final target = _targetFrameNumber;
    if (target == null) return;
    for (final timing in timings) {
      // Engines without frame numbers report -1; then the first report wins.
      if (target < 0 ||
          timing.frameNumber < 0 ||
          timing.frameNumber >= target) {
        _recordTtfd(rasterFinishTime(timing));
        return;
      }
    }
  }

  void _recordTtfd(DateTime at) {
    if (_isDisposed || !_isAwaitingRaster) return;
    final spanName = _pendingSpanName;
    _clearPending();
    // Listening from construction keeps engine timing reports enabled before
    // the target frame rasterizes; afterwards it is no longer needed.
    _stopListeningToFrameTimings();
    _tracer.markTtfd(spanName: spanName, at: at);
    _isTtfdRecorded = true;
    _ttfdMs = _tracer.getReport().ttfdMs;
    notifyListeners();
  }

  void _clearPending() {
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    _targetFrameNumber = null;
    _pendingSpanName = null;
    _isAwaitingRaster = false;
  }

  void _listenToFrameTimings() {
    if (_isListening || _isTtfdRecorded) return;
    _isListening = true;
    SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
  }

  void _stopListeningToFrameTimings() {
    if (!_isListening) return;
    _isListening = false;
    SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
  }
}
