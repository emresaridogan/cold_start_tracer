import '../entities/cold_start_phase.dart';
import '../entities/trace_span.dart';
import '../repositories/cold_start_tracer_repository.dart';

/// Records synchronous or asynchronous trace spans against [ColdStartTracerRepository].
final class RecordTraceSpanUseCase {
  /// Creates the use case.
  const RecordTraceSpanUseCase(this._repository);

  final ColdStartTracerRepository _repository;

  /// Starts a span and returns its id.
  String start({
    required String name,
    required ColdStartPhase phase,
    Map<String, String> metadata = const <String, String>{},
  }) {
    return _repository.startSpan(name: name, phase: phase, metadata: metadata);
  }

  /// Ends the span with [spanId].
  void finish(
    String spanId, {
    TraceSpanStatus status = TraceSpanStatus.completed,
  }) {
    _repository.endSpan(spanId, status: status);
  }

  /// Measures the synchronous [action] as a span.
  T runSync<T>({
    required String name,
    required ColdStartPhase phase,
    required T Function() action,
    Map<String, String> metadata = const <String, String>{},
  }) {
    return _repository.traceSync(
      name: name,
      phase: phase,
      action: action,
      metadata: metadata,
    );
  }

  /// Measures the asynchronous [action] as a span.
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
