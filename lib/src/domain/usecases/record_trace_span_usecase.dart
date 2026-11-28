import '../entities/cold_start_phase.dart';
import '../entities/trace_span.dart';
import '../repositories/cold_start_tracer_repository.dart';

/// Records synchronous or asynchronous trace spans against [ColdStartTracerRepository].
final class RecordTraceSpanUseCase {
  const RecordTraceSpanUseCase(this._repository);

  final ColdStartTracerRepository _repository;

  String start({
    required String name,
    required ColdStartPhase phase,
    Map<String, String> metadata = const <String, String>{},
  }) {
    return _repository.startSpan(name: name, phase: phase, metadata: metadata);
  }

  void finish(
    String spanId, {
    TraceSpanStatus status = TraceSpanStatus.completed,
  }) {
    _repository.endSpan(spanId, status: status);
  }

  Future<T> runAsync<T>({
    required String name,
    required ColdStartPhase phase,
    required Future<T> Function() action,
    Map<String, String> metadata = const <String, String>{},
  }) {
    return _repository.traceAsync(
      name: name,
      phase: phase,
      action: action,
      metadata: metadata,
    );
  }
}
