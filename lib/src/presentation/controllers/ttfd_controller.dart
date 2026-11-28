import 'package:flutter/foundation.dart';

import '../../domain/repositories/cold_start_tracer_repository.dart';

/// Controls screen-level TTFD (Time to Full Display) lifecycle signaling.
final class TtfdController extends ChangeNotifier {
  TtfdController({required this._repository});

  final ColdStartTracerRepository _repository;
  bool _isReady = false;
  double? _ttfdMs;
  bool _isDisposed = false;

  bool get isReady => _isReady;
  double? get ttfdMs => _ttfdMs;

  void markReady({String? spanName}) {
    if (_isDisposed || _isReady) return;
    _repository.markTtfd(spanName: spanName);
    _isReady = true;
    _ttfdMs = _repository.getReport().ttfdMs;
    notifyListeners();
  }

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

  void reset() {
    if (_isDisposed) return;
    if (!_isReady && _ttfdMs == null) return;
    _isReady = false;
    _ttfdMs = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
