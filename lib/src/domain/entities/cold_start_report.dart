import 'cold_start_anomaly.dart';
import 'trace_span.dart';

/// Immutable cold start report snapshot containing TTID, TTFD, and span waterfall.
///
/// All `*Ms` values except [preMainMs] are relative to the session start
/// (`startSession()`, ideally the first line of `main()`).
final class ColdStartReport {
  /// Creates a report snapshot.
  const ColdStartReport({
    required this.sessionStartTimestampIso,
    required this.ttidMs,
    required this.ttfdMs,
    required this.totalDurationMs,
    required this.spans,
    this.preMainMs,
    this.anomalies = const <ColdStartAnomaly>{},
    this.truncatedCount = 0,
  });

  /// UTC wall-clock time of the session start in ISO 8601.
  final String sessionStartTimestampIso;

  /// Session start to the first rasterized frame (Time To Initial Display).
  final double? ttidMs;

  /// Session start to the first rasterized frame with meaningful content (Time To Full Display).
  final double? ttfdMs;

  /// Session start to the latest recorded point.
  final double totalDurationMs;

  /// Spans ordered by start time, including still-running ones.
  final List<TraceSpan> spans;

  /// OS process creation to session start; `null` when unavailable or unreliable.
  final double? preMainMs;

  /// Conditions that make this measurement unreliable.
  final Set<ColdStartAnomaly> anomalies;

  /// Number of spans dropped because of the memory limit.
  final int truncatedCount;

  /// Whether nothing has been recorded yet.
  bool get isEmpty => spans.isEmpty && ttidMs == null && ttfdMs == null;

  /// Whether no [anomalies] were detected; forward only reliable reports to analytics.
  bool get isReliable => anomalies.isEmpty;

  /// True cold start TTID: OS process creation to the first rasterized frame.
  double? get ttidFromProcessStartMs => _fromProcessStart(ttidMs);

  /// True cold start TTFD: OS process creation to the full display frame.
  double? get ttfdFromProcessStartMs => _fromProcessStart(ttfdMs);

  double? _fromProcessStart(double? ms) {
    final preMain = preMainMs;
    if (preMain == null || ms == null) return null;
    return preMain + ms;
  }

  /// Returns a copy with the given fields replaced.
  ColdStartReport copyWith({
    String? sessionStartTimestampIso,
    double? ttidMs,
    double? ttfdMs,
    double? totalDurationMs,
    List<TraceSpan>? spans,
    double? preMainMs,
    Set<ColdStartAnomaly>? anomalies,
    int? truncatedCount,
  }) {
    return ColdStartReport(
      sessionStartTimestampIso:
          sessionStartTimestampIso ?? this.sessionStartTimestampIso,
      ttidMs: ttidMs ?? this.ttidMs,
      ttfdMs: ttfdMs ?? this.ttfdMs,
      totalDurationMs: totalDurationMs ?? this.totalDurationMs,
      spans: spans ?? this.spans,
      preMainMs: preMainMs ?? this.preMainMs,
      anomalies: anomalies ?? this.anomalies,
      truncatedCount: truncatedCount ?? this.truncatedCount,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ColdStartReport &&
        other.sessionStartTimestampIso == sessionStartTimestampIso &&
        other.ttidMs == ttidMs &&
        other.ttfdMs == ttfdMs &&
        other.totalDurationMs == totalDurationMs &&
        other.preMainMs == preMainMs &&
        other.truncatedCount == truncatedCount &&
        other.anomalies.length == anomalies.length &&
        other.anomalies.containsAll(anomalies) &&
        _listEquals(other.spans, spans);
  }

  @override
  int get hashCode => Object.hash(
    sessionStartTimestampIso,
    ttidMs,
    ttfdMs,
    totalDurationMs,
    preMainMs,
    truncatedCount,
    Object.hashAllUnordered(anomalies),
    Object.hashAll(spans),
  );

  static bool _listEquals(List<TraceSpan> a, List<TraceSpan> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
