/// Technical limits and schema keys for `cold_start_tracer`.
final class TracerLimits {
  const TracerLimits._();

  /// Default maximum number of retained spans.
  static const int maxSpanCount = 256;

  /// Maximum metadata entries kept per span.
  static const int maxMetadataEntries = 16;

  /// Frame budget at 60 Hz.
  static const double frameBudgetMs = 16.6;

  /// Pre-main durations above this mean the process was not started by a user launch.
  static const double maxPreMainMs = 60000;

  /// How long to wait for engine frame timings before falling back to the build time.
  static const Duration rasterTimingTimeout = Duration(seconds: 2);

  // Structured JSON schema keys (technical identifiers, not UI copy).
  static const String keySessionStartIso = 'sessionStartTimestampIso';
  static const String keyPreMainMs = 'preMainMs';
  static const String keyTtidMs = 'ttidMs';
  static const String keyTtfdMs = 'ttfdMs';
  static const String keyTtidFromProcessStartMs = 'ttidFromProcessStartMs';
  static const String keyTtfdFromProcessStartMs = 'ttfdFromProcessStartMs';
  static const String keyTotalDurationMs = 'totalDurationMs';
  static const String keyAnomalies = 'anomalies';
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
