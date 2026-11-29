import 'dart:async';
import 'dart:ui' show FrameTiming;

import 'package:flutter/widgets.dart';

import '../../domain/entities/cold_start_anomaly.dart';
import '../../domain/repositories/cold_start_tracer_repository.dart';
import 'frame_raster_time.dart';

/// Records TTID at the engine's raster-finish time of the first frame and
/// flags [ColdStartAnomaly.backgrounded] if the app is paused before TTFD.
///
/// Uses [FrameTiming] wall-clock stamps rather than callback arrival, so the
/// value is exact even when the engine batches timing reports. Frames held by
/// `deferFirstFrame()` (e.g. a preserved native splash) are not counted.
final class ColdStartTtidObserver with WidgetsBindingObserver {
  /// Creates an observer; call [attach] before `runApp()`.
  ColdStartTtidObserver({required ColdStartTracerRepository repository})
    : _repository = repository;

  final ColdStartTracerRepository _repository;
  int _generation = 0;
  String? _spanName;
  bool _isAttached = false;
  bool _isObservingLifecycle = false;
  bool _hasMarkedTtid = false;
  bool _isDisposed = false;

  /// Whether the observer is waiting for the first frame.
  bool get isAttached => _isAttached;

  /// Whether TTID has been recorded.
  bool get hasMarkedTtid => _hasMarkedTtid;

  /// Starts waiting for the first rasterized frame.
  void attach({String? spanName}) {
    if (_isDisposed || _isAttached || _hasMarkedTtid) return;
    _isAttached = true;
    _spanName = spanName;
    final binding = WidgetsBinding.instance;
    if (!_isObservingLifecycle) {
      _isObservingLifecycle = true;
      binding.addObserver(this);
    }
    if (binding.lifecycleState == AppLifecycleState.paused) {
      _repository.markAnomaly(ColdStartAnomaly.backgrounded);
    }
    if (binding.firstFrameRasterized) {
      // Attached after the first frame: the next frame is the closest observable point.
      final generation = _generation;
      unawaited(
        binding.endOfFrame.then((_) {
          if (generation == _generation) _mark(DateTime.now());
        }),
      );
    } else {
      binding.addTimingsCallback(_onTimings);
    }
  }

  /// Clears state so [attach] can measure again.
  void reset() {
    if (_isDisposed) return;
    _detach();
    _generation++;
    _hasMarkedTtid = false;
  }

  /// Stops all listening.
  void dispose() {
    _detach();
    _isDisposed = true;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused) return;
    if (_repository.getReport().ttfdMs != null) {
      _stopObservingLifecycle();
      return;
    }
    _repository.markAnomaly(ColdStartAnomaly.backgrounded);
  }

  void _onTimings(List<FrameTiming> timings) {
    if (timings.isNotEmpty) _mark(rasterFinishTime(timings.first));
  }

  void _mark(DateTime at) {
    if (_isDisposed || !_isAttached || _hasMarkedTtid) return;
    WidgetsBinding.instance.removeTimingsCallback(_onTimings);
    _isAttached = false;
    _hasMarkedTtid = true;
    _repository.markTtid(spanName: _spanName, at: at);
  }

  void _detach() {
    if (_isAttached) {
      WidgetsBinding.instance.removeTimingsCallback(_onTimings);
      _isAttached = false;
    }
    _stopObservingLifecycle();
  }

  void _stopObservingLifecycle() {
    if (!_isObservingLifecycle) return;
    _isObservingLifecycle = false;
    WidgetsBinding.instance.removeObserver(this);
  }
}
