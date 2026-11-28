/// Technical limits and schema keys for [cold_start_tracer].
final class TracerLimits {
  const TracerLimits._();

  static const int maxSpanCount = 256;
  static const int maxMetadataEntries = 16;
  static const double frameBudgetMs = 16.6;

  // Structured JSON schema keys (technical identifiers, not UI copy).
  static const String keyProcessStartIso = 'processStartTimestampIso';
  static const String keyTtidMs = 'ttidMs';
  static const String keyTtfdMs = 'ttfdMs';
  static const String keyTotalDurationMs = 'totalDurationMs';
  static const String keyTruncatedCount = 'truncatedCount';
  static const String keySpans = 'spans';
  static const String keySpanId = 'id';
  static const String keySpanName = 'name';
  static const String keySpanPhase = 'phase';
  static const String keySpanStartMs = 'startMs';
  static const String keySpanEndMs = 'endMs';
  static const String keySpanDurationMs = 'durationMs';
  static const String keySpanStatus = 'status';
  static const String keySpanMetadata = 'metadata';
}
