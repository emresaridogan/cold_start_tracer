import 'trace_span.dart';

/// Immutable cold start report snapshot containing TTID, TTFD, and span waterfall.
final class ColdStartReport {
  const ColdStartReport({
    required this.processStartTimestampIso,
    required this.ttidMs,
    required this.ttfdMs,
    required this.totalDurationMs,
    required this.spans,
    this.truncatedCount = 0,
  });

  final String processStartTimestampIso;
  final double? ttidMs;
  final double? ttfdMs;
  final double totalDurationMs;
  final List<TraceSpan> spans;
  final int truncatedCount;

  bool get isEmpty => spans.isEmpty && ttidMs == null && ttfdMs == null;

  ColdStartReport copyWith({
    String? processStartTimestampIso,
    double? ttidMs,
    double? ttfdMs,
    double? totalDurationMs,
    List<TraceSpan>? spans,
    int? truncatedCount,
  }) {
    return ColdStartReport(
      processStartTimestampIso:
          processStartTimestampIso ?? this.processStartTimestampIso,
      ttidMs: ttidMs ?? this.ttidMs,
      ttfdMs: ttfdMs ?? this.ttfdMs,
      totalDurationMs: totalDurationMs ?? this.totalDurationMs,
      spans: spans ?? this.spans,
      truncatedCount: truncatedCount ?? this.truncatedCount,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ColdStartReport &&
        other.processStartTimestampIso == processStartTimestampIso &&
        other.ttidMs == ttidMs &&
        other.ttfdMs == ttfdMs &&
        other.totalDurationMs == totalDurationMs &&
        other.truncatedCount == truncatedCount &&
        _listEquals(other.spans, spans);
  }

  @override
  int get hashCode => Object.hash(
        processStartTimestampIso,
        ttidMs,
        ttfdMs,
        totalDurationMs,
        truncatedCount,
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
