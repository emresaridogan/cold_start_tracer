import 'package:flutter/scheduler.dart';

import '../../domain/repositories/cold_start_tracer_repository.dart';

/// Captures the first rendered frame (TTID) once via [SchedulerBinding].
final class ColdStartTtidObserver {
  ColdStartTtidObserver({required this._repository});

  final ColdStartTracerRepository _repository;
  bool _isAttached = false;
  bool _hasMarkedTtid = false;
  bool _isDisposed = false;

  bool get isAttached => _isAttached;
  bool get hasMarkedTtid => _hasMarkedTtid;

  void attach({String? spanName}) {
    if (_isDisposed || _isAttached || _hasMarkedTtid) return;
    _isAttached = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _isAttached = false;
      if (_isDisposed || _hasMarkedTtid) return;
      _hasMarkedTtid = true;
      _repository.markTtid(spanName: spanName);
    });
  }

  void reset() {
    if (_isDisposed) return;
    _hasMarkedTtid = false;
    _isAttached = false;
  }

  void dispose() {
    _isDisposed = true;
    _isAttached = false;
  }
}
