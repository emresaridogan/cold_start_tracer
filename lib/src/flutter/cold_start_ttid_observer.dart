import 'dart:async';
import 'dart:ui' show FrameTiming;

import 'package:flutter/widgets.dart';

import '../core/cold_start_anomaly.dart';
import '../core/cold_start_tracer.dart';
import 'frame_raster_finish_time.dart';

/// Records TTID at the engine's raster-finish time of the first frame and
/// flags [ColdStartAnomaly.backgrounded] if the app is paused before TTFD.
///
/// Uses [FrameTiming] wall-clock stamps rather than callback arrival, so the
/// value is exact even when the engine batches timing reports. Frames held by
/// `deferFirstFrame()` (e.g. a preserved native splash) are not counted.
final class ColdStartTtidObserver with WidgetsBindingObserver {
  /// Creates an observer; call [attach] before `runApp()`.
  ColdStartTtidObserver({required ColdStartTracer tracer}) : _tracer = tracer;

  final ColdStartTracer _tracer;
  int _attachEpoch = 0;
  String? _spanName;
  bool _isWaitingForFirstFrame = false;
  bool _isObservingAppLifecycle = false;
  bool _hasMarkedTtid = false;
  bool _isDisposed = false;

  /// Whether the observer is waiting for the first frame.
  bool get isWaitingForFirstFrame => _isWaitingForFirstFrame;

  /// Whether TTID has been recorded.
  bool get hasMarkedTtid => _hasMarkedTtid;

  /// Starts waiting for the first rasterized frame.
  void attach({String? spanName}) {
    if (_isDisposed || _isWaitingForFirstFrame || _hasMarkedTtid) return;
    _isWaitingForFirstFrame = true;
    _spanName = spanName;
    final binding = WidgetsBinding.instance;
    if (!_isObservingAppLifecycle) {
      _isObservingAppLifecycle = true;
      binding.addObserver(this);
    }
    if (binding.lifecycleState == AppLifecycleState.paused) {
      _tracer.markAnomaly(ColdStartAnomaly.backgrounded);
    }
    if (binding.firstFrameRasterized) {
      // Attached after the first frame: the next frame is the closest observable point.
      final epoch = _attachEpoch;
      unawaited(
        binding.endOfFrame.then((_) {
          if (epoch == _attachEpoch) _recordTtid(DateTime.now());
        }),
      );
    } else {
      binding.addTimingsCallback(_onFrameTimings);
    }
  }

  /// Clears state so [attach] can measure again.
  void reset() {
    if (_isDisposed) return;
    _stopWaiting();
    _attachEpoch++;
    _hasMarkedTtid = false;
  }

  /// Stops all listening.
  void dispose() {
    _stopWaiting();
    _isDisposed = true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused) return;
    if (_tracer.getReport().ttfdMs != null) {
      _stopObservingAppLifecycle();
      return;
    }
    _tracer.markAnomaly(ColdStartAnomaly.backgrounded);
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (timings.isNotEmpty) _recordTtid(rasterFinishTime(timings.first));
  }

  void _recordTtid(DateTime at) {
    if (_isDisposed || !_isWaitingForFirstFrame || _hasMarkedTtid) return;
    WidgetsBinding.instance.removeTimingsCallback(_onFrameTimings);
    _isWaitingForFirstFrame = false;
    _hasMarkedTtid = true;
    _tracer.markTtid(spanName: _spanName, at: at);
  }

  void _stopWaiting() {
    if (_isWaitingForFirstFrame) {
      WidgetsBinding.instance.removeTimingsCallback(_onFrameTimings);
      _isWaitingForFirstFrame = false;
    }
    _stopObservingAppLifecycle();
  }

  void _stopObservingAppLifecycle() {
    if (!_isObservingAppLifecycle) return;
    _isObservingAppLifecycle = false;
    WidgetsBinding.instance.removeObserver(this);
  }
}
