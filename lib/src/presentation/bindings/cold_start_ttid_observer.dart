import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../domain/repositories/cold_start_tracer_repository.dart';

/// Captures the first rasterized frame (TTID) once via [WidgetsBinding].
final class ColdStartTtidObserver {
  ColdStartTtidObserver({required this._repository});

  final ColdStartTracerRepository _repository;
  int _generation = 0;
  bool _isAttached = false;
  bool _hasMarkedTtid = false;
  bool _isDisposed = false;

  bool get isAttached => _isAttached;
  bool get hasMarkedTtid => _hasMarkedTtid;

  void attach({String? spanName}) {
    if (_isDisposed || _isAttached || _hasMarkedTtid) return;
    _isAttached = true;
    final generation = _generation;
    final binding = WidgetsBinding.instance;
    // Rasterization (not post-frame) respects deferFirstFrame, e.g. a preserved native splash.
    final frame = binding.firstFrameRasterized
        ? binding.endOfFrame
        : binding.waitUntilFirstFrameRasterized;
    unawaited(
      frame.then((_) {
        if (_isDisposed || generation != _generation || _hasMarkedTtid) {
          return;
        }
        _isAttached = false;
        _hasMarkedTtid = true;
        _repository.markTtid(spanName: spanName);
      }),
    );
  }

  void reset() {
    if (_isDisposed) return;
    _generation++;
    _hasMarkedTtid = false;
    _isAttached = false;
  }

  void dispose() {
    _isDisposed = true;
    _isAttached = false;
  }
}
