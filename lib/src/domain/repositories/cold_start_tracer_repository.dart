import '../entities/cold_start_anomaly.dart';
import '../entities/cold_start_phase.dart';
import '../entities/cold_start_report.dart';
import '../entities/trace_span.dart';

/// Contract for recording and observing cold start, TTID, and TTFD spans.
abstract interface class ColdStartTracerRepository {
  /// Starts a new measurement session; call it as the first line of `main()`.
  void startSession();

  /// Starts a span and returns its id, or an empty id when the span limit is hit.
  String startSpan({
    required String name,
    required ColdStartPhase phase,
    Map<String, String> metadata = const <String, String>{},
  });

  /// Ends the span with [spanId]; unknown or stale ids are ignored.
  void endSpan(
    String spanId, {
    TraceSpanStatus status = TraceSpanStatus.completed,
  });

  /// Measures [action] as a span; failures mark it [TraceSpanStatus.failed] and rethrow.
  T traceSync<T>({
    required String name,
    required ColdStartPhase phase,
    required T Function() action,
    Map<String, String> metadata = const <String, String>{},
  });

  /// Measures the async [action] as a span; failures mark it [TraceSpanStatus.failed] and rethrow.
  Future<T> traceAsync<T>({
    required String name,
    required ColdStartPhase phase,
    required Future<T> Function() action,
    Map<String, String> metadata = const <String, String>{},
  });

  /// Records TTID once, at wall-clock [at] (defaults to now).
  void markTtid({String? spanName, DateTime? at});

  /// Records TTFD once, at wall-clock [at] (defaults to now).
  void markTtfd({String? spanName, DateTime? at});

  /// Flags the current session as unreliable.
  void markAnomaly(ColdStartAnomaly anomaly);

  /// Returns the current report snapshot.
  ColdStartReport getReport();

  /// Emits a report snapshot after every change.
  Stream<ColdStartReport> watchReport();

  /// Clears the session; [startSession] begins a new one.
  void reset();
}
