/// Technical limits for `cold_start_tracer`.
final class TracerLimits {
  const TracerLimits._();

  /// Default maximum number of retained spans.
  static const int maxSpanCount = 256;

  /// Maximum metadata entries kept per span.
  static const int maxMetadataEntries = 16;

  /// Pre-main durations above this mean the process was not started by a user launch.
  static const double maxPreMainMs = 60000;

  /// How long to wait for engine frame timings before falling back to the build time.
  static const Duration rasterTimingTimeout = Duration(seconds: 2);
}
