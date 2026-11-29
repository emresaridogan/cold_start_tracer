import 'dart:convert';

import '../../domain/constants/tracer_limits.dart';
import '../../domain/entities/cold_start_report.dart';
import '../../domain/entities/trace_span.dart';

/// Produces structured JSON strings from [ColdStartReport] without PII.
final class ColdStartJsonExporter {
  /// Creates the exporter.
  const ColdStartJsonExporter();

  /// Converts [report] to a JSON-compatible map (e.g. for analytics events).
  Map<String, Object?> toJsonMap(ColdStartReport report) {
    return <String, Object?>{
      TracerLimits.keySessionStartIso: report.sessionStartTimestampIso,
      TracerLimits.keyPreMainMs: _roundMs(report.preMainMs),
      TracerLimits.keyTtidMs: _roundMs(report.ttidMs),
      TracerLimits.keyTtfdMs: _roundMs(report.ttfdMs),
      TracerLimits.keyTtidFromProcessStartMs: _roundMs(
        report.ttidFromProcessStartMs,
      ),
      TracerLimits.keyTtfdFromProcessStartMs: _roundMs(
        report.ttfdFromProcessStartMs,
      ),
      TracerLimits.keyTotalDurationMs: _roundMs(report.totalDurationMs),
      TracerLimits.keyAnomalies: [for (final a in report.anomalies) a.name],
      TracerLimits.keyTruncatedCount: report.truncatedCount,
      TracerLimits.keySpans: report.spans
          .map(_spanToMap)
          .toList(growable: false),
    };
  }

  /// Converts [report] to a JSON string.
  String export(ColdStartReport report, {bool pretty = true}) {
    final map = toJsonMap(report);
    if (!pretty) {
      return jsonEncode(map);
    }
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert(map);
  }

  Map<String, Object?> _spanToMap(TraceSpan span) {
    return <String, Object?>{
      TracerLimits.keySpanId: span.id,
      TracerLimits.keySpanName: span.name,
      TracerLimits.keySpanPhase: span.phase.name,
      TracerLimits.keySpanStartMs: _roundMs(span.startMs),
      TracerLimits.keySpanEndMs: _roundMs(span.endMs),
      TracerLimits.keySpanDurationMs: _roundMs(span.durationMs),
      TracerLimits.keySpanStatus: span.status.name,
      if (span.metadata.isNotEmpty) TracerLimits.keySpanMetadata: span.metadata,
    };
  }

  double? _roundMs(double? value) {
    if (value == null) return null;
    return (value * 100).roundToDouble() / 100.0;
  }
}
