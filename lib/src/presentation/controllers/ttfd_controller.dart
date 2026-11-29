import 'dart:async';
import 'dart:ui' show FrameTiming, PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../../domain/constants/tracer_limits.dart';
import '../../domain/repositories/cold_start_tracer_repository.dart';
import '../bindings/frame_raster_time.dart';

/// Controls screen-level TTFD (Time to Full Display) lifecycle signaling.
///
/// TTFD is recorded at the engine's raster-finish time of the frame that shows
/// the full content, not when the frame was built. Create it after
/// `WidgetsFlutterBinding.ensureInitialized()` (e.g. in `initState`).
final class TtfdController extends ChangeNotifier {
  /// Creates a controller; [rasterTimeout] bounds the wait for engine frame
  /// timings before falling back to the frame build time.
  TtfdController({
    required ColdStartTracerRepository repository,
    Duration rasterTimeout = TracerLimits.rasterTimingTimeout,
  }) : _repository = repository,
       _rasterTimeout = rasterTimeout {
    _listenToTimings();
  }

  final ColdStartTracerRepository _repository;
  final Duration _rasterTimeout;
  bool _isReady = false;
  bool _isPending = false;
  bool _isListening = false;
  int? _targetFrame;
  String? _pendingSpanName;
  Timer? _fallbackTimer;
  double? _ttfdMs;
  bool _isDisposed = false;

  /// Whether TTFD has been recorded.
  bool get isReady => _isReady;

  /// Recorded TTFD relative to the session start.
  double? get ttfdMs => _ttfdMs;

  /// Records TTFD at the raster end of the next presented frame.
  ///
  /// Call it once the full content is on screen (e.g. right after `setState`
  /// with loaded data). When called from a post-frame callback, the current
  /// frame is used.
  void markReady({String? spanName}) {
    if (_isDisposed || _isReady || _isPending) return;
    _isPending = true;
    _pendingSpanName = spanName;
    _listenToTimings();
    final binding = SchedulerBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.postFrameCallbacks) {
      _awaitRasterOfCurrentFrame();
    } else {
      binding
        ..addPostFrameCallback((_) => _awaitRasterOfCurrentFrame())
        ..ensureVisualUpdate();
    }
  }

  /// Pulls the TTFD state from the repository.
  void syncFromReport() {
    if (_isDisposed) return;
    final reportTtfd = _repository.getReport().ttfdMs;
    final nextReady = reportTtfd != null;
    if (_isReady != nextReady || _ttfdMs != reportTtfd) {
      _isReady = nextReady;
      _ttfdMs = reportTtfd;
      notifyListeners();
    }
  }

  /// Clears state so TTFD can be measured again.
  void reset() {
    if (_isDisposed) return;
    _clearPending();
    final hadValue = _isReady || _ttfdMs != null;
    _isReady = false;
    _ttfdMs = null;
    _listenToTimings();
    if (hadValue) notifyListeners();
  }

  @override
  void dispose() {
    _clearPending();
    _stopListeningToTimings();
    _isDisposed = true;
    super.dispose();
  }

  void _awaitRasterOfCurrentFrame() {
    if (_isDisposed || !_isPending) return;
    _targetFrame = PlatformDispatcher.instance.frameData.frameNumber;
    final builtAt = DateTime.now();
    _fallbackTimer = Timer(_rasterTimeout, () => _complete(builtAt));
  }

  void _onTimings(List<FrameTiming> timings) {
    final target = _targetFrame;
    if (target == null) return;
    for (final timing in timings) {
      // Engines without frame numbers report -1; then the first report wins.
      if (target < 0 ||
          timing.frameNumber < 0 ||
          timing.frameNumber >= target) {
        _complete(rasterFinishTime(timing));
        return;
      }
    }
  }

  void _complete(DateTime at) {
    if (_isDisposed || !_isPending) return;
    final spanName = _pendingSpanName;
    _clearPending();
    // Listening from construction keeps engine timing reports enabled before
    // the target frame rasterizes; afterwards it is no longer needed.
    _stopListeningToTimings();
    _repository.markTtfd(spanName: spanName, at: at);
    _isReady = true;
    _ttfdMs = _repository.getReport().ttfdMs;
    notifyListeners();
  }

  void _clearPending() {
    _fallbackTimer?.cancel();
    _fallbackTimer = null;
    _targetFrame = null;
    _pendingSpanName = null;
    _isPending = false;
  }

  void _listenToTimings() {
    if (_isListening || _isReady) return;
    _isListening = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  void _stopListeningToTimings() {
    if (!_isListening) return;
    _isListening = false;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
  }
}
