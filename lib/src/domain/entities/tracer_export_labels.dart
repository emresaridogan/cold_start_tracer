import 'cold_start_phase.dart';
import 'trace_span.dart';

/// Externalized label contract injected by the host app (zero hardcoded copy).
final class TracerExportLabels {
  const TracerExportLabels({
    required this.reportTitle,
    required this.ttidLabel,
    required this.ttfdLabel,
    required this.totalLabel,
    required this.notRecordedLabel,
    required this.truncatedNoticeBuilder,
    required this.phaseLabelBuilder,
    required this.statusLabelBuilder,
    required this.durationFormatter,
  });

  final String reportTitle;
  final String ttidLabel;
  final String ttfdLabel;
  final String totalLabel;
  final String notRecordedLabel;
  final String Function(int count) truncatedNoticeBuilder;
  final String Function(ColdStartPhase phase) phaseLabelBuilder;
  final String Function(TraceSpanStatus status) statusLabelBuilder;
  final String Function(double ms) durationFormatter;
}
