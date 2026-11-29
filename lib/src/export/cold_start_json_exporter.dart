import 'dart:convert';

import '../core/cold_start_report.dart';
import '../core/trace_span.dart';

/// Produces structured JSON strings from [ColdStartReport] without PII.
final class ColdStartJsonExporter {
  /// Creates the exporter.
  const ColdStartJsonExporter();

  // JSON schema keys: technical identifiers, not UI copy.
  static const String _keySessionStartIso = 'sessionStartTimestampIso';
  static const String _keyPreMainMs = 'preMainMs';
  static const String _keyTtidMs = 'ttidMs';
  static const String _keyTtfdMs = 'ttfdMs';
  static const String _keyTtidFromProcessStartMs = 'ttidFromProcessStartMs';
  static const String _keyTtfdFromProcessStartMs = 'ttfdFromProcessStartMs';
  static const String _keyTotalDurationMs = 'totalDurationMs';
  static const String _keyAnomalies = 'anomalies';
  static const String _keyTruncatedCount = 'truncatedCount';
  static const String _keySpans = 'spans';
  static const String _keySpanId = 'id';
  static const String _keySpanName = 'name';
  static const String _keySpanPhase = 'phase';
  static const String _keySpanStartMs = 'startMs';
  static const String _keySpanEndMs = 'endMs';
  static const String _keySpanDurationMs = 'durationMs';
  static const String _keySpanStatus = 'status';
  static const String _keySpanMetadata = 'metadata';

  /// Converts [report] to a JSON-compatible map (e.g. for analytics events).
  Map<String, Object?> toJsonMap(ColdStartReport report) {
    return <String, Object?>{
      _keySessionStartIso: report.sessionStartTimestampIso,
      _keyPreMainMs: _roundMs(report.preMainMs),
      _keyTtidMs: _roundMs(report.ttidMs),
      _keyTtfdMs: _roundMs(report.ttfdMs),
      _keyTtidFromProcessStartMs: _roundMs(report.ttidFromProcessStartMs),
      _keyTtfdFromProcessStartMs: _roundMs(report.ttfdFromProcessStartMs),
      _keyTotalDurationMs: _roundMs(report.totalDurationMs),
      _keyAnomalies: [for (final a in report.anomalies) a.name],
      _keyTruncatedCount: report.truncatedCount,
      _keySpans: report.spans.map(_spanToMap).toList(growable: false),
    };
  }

  /// Converts [report] to a JSON string.
  String toJsonString(ColdStartReport report, {bool pretty = true}) {
    final map = toJsonMap(report);
    if (!pretty) {
      return jsonEncode(map);
    }
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert(map);
  }

  Map<String, Object?> _spanToMap(TraceSpan span) {
    return <String, Object?>{
      _keySpanId: span.id,
      _keySpanName: span.name,
      _keySpanPhase: span.phase.name,
      _keySpanStartMs: _roundMs(span.startMs),
      _keySpanEndMs: _roundMs(span.endMs),
      _keySpanDurationMs: _roundMs(span.durationMs),
      _keySpanStatus: span.status.name,
      if (span.metadata.isNotEmpty) _keySpanMetadata: span.metadata,
    };
  }

  double? _roundMs(double? value) {
    if (value == null) return null;
    return (value * 100).roundToDouble() / 100.0;
  }
}
