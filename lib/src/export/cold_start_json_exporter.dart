import 'dart:convert';

import '../core/cold_start_anomaly.dart';
import '../core/cold_start_phase.dart';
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

  /// Parses a [ColdStartReport] from a JSON map produced by [toJsonMap].
  ColdStartReport fromJsonMap(Map<String, Object?> map) {
    final sessionStart = map[_keySessionStartIso];
    if (sessionStart is! String || sessionStart.isEmpty) {
      throw const FormatException(
        'Missing or invalid "sessionStartTimestampIso" field.',
      );
    }

    final rawSpans = map[_keySpans];
    final spans = <TraceSpan>[];
    if (rawSpans is List<Object?>) {
      for (final entry in rawSpans) {
        if (entry is! Map<Object?, Object?>) {
          throw const FormatException('Invalid span entry in "spans" list.');
        }
        spans.add(_spanFromMap(_stringKeyedMap(entry)));
      }
    } else if (rawSpans != null) {
      throw const FormatException('Invalid "spans" field: expected a list.');
    }

    final rawAnomalies = map[_keyAnomalies];
    final anomalies = <ColdStartAnomaly>{};
    if (rawAnomalies is List<Object?>) {
      for (final item in rawAnomalies) {
        if (item is String) {
          final parsed = _parseAnomaly(item);
          if (parsed != null) anomalies.add(parsed);
        }
      }
    }

    final totalDurationMs = _optionalDouble(map[_keyTotalDurationMs]) ?? 0.0;
    final truncatedRaw = map[_keyTruncatedCount];
    final truncatedCount = truncatedRaw is num ? truncatedRaw.toInt() : 0;

    return ColdStartReport(
      sessionStartTimestampIso: sessionStart,
      preMainMs: _optionalDouble(map[_keyPreMainMs]),
      ttidMs: _optionalDouble(map[_keyTtidMs]),
      ttfdMs: _optionalDouble(map[_keyTtfdMs]),
      totalDurationMs: totalDurationMs,
      spans: List<TraceSpan>.unmodifiable(spans),
      anomalies: Set<ColdStartAnomaly>.unmodifiable(anomalies),
      truncatedCount: truncatedCount,
    );
  }

  /// Parses a [ColdStartReport] from a JSON string.
  ColdStartReport fromJsonString(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<Object?, Object?>) {
      throw const FormatException(
        'Expected a JSON object for ColdStartReport.',
      );
    }
    return fromJsonMap(_stringKeyedMap(decoded));
  }

  TraceSpan _spanFromMap(Map<String, Object?> map) {
    final id = map[_keySpanId];
    final name = map[_keySpanName];
    final phaseRaw = map[_keySpanPhase];
    final startMs = _optionalDouble(map[_keySpanStartMs]);
    final statusRaw = map[_keySpanStatus];

    if (id is! String ||
        name is! String ||
        phaseRaw is! String ||
        startMs == null ||
        statusRaw is! String) {
      throw const FormatException('Missing required fields on TraceSpan.');
    }

    final phase = _parsePhase(phaseRaw);
    final status = _parseStatus(statusRaw);
    final rawMeta = map[_keySpanMetadata];
    final metadata = <String, String>{};
    if (rawMeta is Map<Object?, Object?>) {
      for (final entry in rawMeta.entries) {
        if (entry.key is String && entry.value != null) {
          metadata[entry.key! as String] = entry.value.toString();
        }
      }
    }

    return TraceSpan(
      id: id,
      name: name,
      phase: phase,
      startMs: startMs,
      endMs: _optionalDouble(map[_keySpanEndMs]),
      durationMs: _optionalDouble(map[_keySpanDurationMs]),
      status: status,
      metadata: Map<String, String>.unmodifiable(metadata),
    );
  }

  static Map<String, Object?> _stringKeyedMap(Map<Object?, Object?> raw) {
    return <String, Object?>{
      for (final entry in raw.entries)
        if (entry.key is String) entry.key! as String: entry.value,
    };
  }

  static double? _optionalDouble(Object? value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    throw FormatException('Expected numeric value, got $value.');
  }

  static ColdStartAnomaly? _parseAnomaly(String raw) {
    for (final value in ColdStartAnomaly.values) {
      if (value.name == raw) return value;
    }
    return null;
  }

  static ColdStartPhase _parsePhase(String raw) {
    for (final value in ColdStartPhase.values) {
      if (value.name == raw) return value;
    }
    return ColdStartPhase.custom;
  }

  static TraceSpanStatus _parseStatus(String raw) {
    for (final value in TraceSpanStatus.values) {
      if (value.name == raw) return value;
    }
    return TraceSpanStatus.completed;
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
