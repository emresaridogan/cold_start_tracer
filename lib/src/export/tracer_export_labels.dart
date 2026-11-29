import '../core/cold_start_anomaly.dart';
import '../core/cold_start_phase.dart';
import '../core/trace_span.dart';

/// Label contract; the host app may override it, defaulting to [TracerExportLabels.en].
final class TracerExportLabels {
  /// Creates labels, typically from the app's l10n strings.
  const TracerExportLabels({
    required this.reportTitle,
    required this.preMain,
    required this.ttid,
    required this.ttfd,
    required this.total,
    required this.notRecorded,
    required this.truncatedNotice,
    required this.anomalyLabel,
    required this.phaseLabel,
    required this.statusLabel,
    required this.formatDuration,
  });

  /// Default English labels for logs and debugging.
  const TracerExportLabels.en()
    : reportTitle = 'Cold Start Report',
      preMain = 'Pre-main',
      ttid = 'TTID',
      ttfd = 'TTFD',
      total = 'Total',
      notRecorded = 'not recorded',
      truncatedNotice = _enTruncated,
      anomalyLabel = _enAnomaly,
      phaseLabel = _enPhase,
      statusLabel = _enStatus,
      formatDuration = _enDuration;

  /// Report heading.
  final String reportTitle;

  /// Label for the process start to `main()` duration.
  final String preMain;

  /// Label for Time To Initial Display.
  final String ttid;

  /// Label for Time To Full Display.
  final String ttfd;

  /// Label for the total duration.
  final String total;

  /// Placeholder for metrics that were not recorded.
  final String notRecorded;

  /// Notice for spans dropped by the memory limit.
  final String Function(int count) truncatedNotice;

  /// Notice for a detected [ColdStartAnomaly].
  final String Function(ColdStartAnomaly anomaly) anomalyLabel;

  /// Label for a [ColdStartPhase].
  final String Function(ColdStartPhase phase) phaseLabel;

  /// Label for a [TraceSpanStatus].
  final String Function(TraceSpanStatus status) statusLabel;

  /// Formats a millisecond duration.
  final String Function(double ms) formatDuration;

  static String _enTruncated(int count) =>
      '$count older spans dropped (memory limit).';

  static String _enAnomaly(ColdStartAnomaly anomaly) => switch (anomaly) {
    ColdStartAnomaly.prewarmed => 'Unreliable: iOS prewarmed the process.',
    ColdStartAnomaly.backgrounded =>
      'Unreliable: app was backgrounded during startup.',
    ColdStartAnomaly.preMainTooLong =>
      'Pre-main discarded: process started long before main().',
  };

  static String _enPhase(ColdStartPhase phase) => phase.name;

  static String _enStatus(TraceSpanStatus status) => status.name;

  static String _enDuration(double ms) => '${ms.toStringAsFixed(1)} ms';
}
