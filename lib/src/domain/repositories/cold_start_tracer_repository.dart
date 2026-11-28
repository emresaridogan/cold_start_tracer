import '../entities/cold_start_phase.dart';
import '../entities/cold_start_report.dart';
import '../entities/trace_span.dart';

/// Contract for recording and observing cold start, TTID, and TTFD spans.
abstract interface class ColdStartTracerRepository {
  void startSession();

  String startSpan({
    required String name,
    required ColdStartPhase phase,
    Map<String, String> metadata = const <String, String>{},
  });

  void endSpan(
    String spanId, {
    TraceSpanStatus status = TraceSpanStatus.completed,
  });

  Future<T> traceAsync<T>({
    required String name,
    required ColdStartPhase phase,
    required Future<T> Function() action,
    Map<String, String> metadata = const <String, String>{},
  });

  void markTtid({String? spanName});

  void markTtfd({String? spanName});

  ColdStartReport getReport();

  Stream<ColdStartReport> watchReport();

  void reset();
}
