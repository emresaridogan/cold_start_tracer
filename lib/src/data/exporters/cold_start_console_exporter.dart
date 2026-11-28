import 'dart:math' as math;

import '../../domain/entities/cold_start_report.dart';
import '../../domain/entities/tracer_export_labels.dart';
import '../../domain/usecases/export_cold_start_report_usecase.dart';
import 'cold_start_json_exporter.dart';

/// Produces readable ASCII waterfall console output using injected [TracerExportLabels].
final class ColdStartConsoleExporter implements ColdStartReportFormatter {
  const ColdStartConsoleExporter({
    this._jsonExporter = const ColdStartJsonExporter(),
  });

  final ColdStartJsonExporter _jsonExporter;

  @override
  String formatJson(ColdStartReport report) {
    return _jsonExporter.export(report);
  }

  @override
  String formatConsole(
    ColdStartReport report, {
    required TracerExportLabels labels,
  }) {
    final buffer = StringBuffer()
      ..writeln('=== ${labels.reportTitle} ===')
      ..writeln(
        '${labels.ttidLabel}: ${_formatOptionalMs(report.ttidMs, labels)} | '
        '${labels.ttfdLabel}: ${_formatOptionalMs(report.ttfdMs, labels)} | '
        '${labels.totalLabel}: ${labels.durationFormatter(report.totalDurationMs)}',
      );

    if (report.truncatedCount > 0) {
      buffer.writeln(labels.truncatedNoticeBuilder(report.truncatedCount));
    }

    if (report.spans.isEmpty) {
      buffer.writeln(labels.notRecordedLabel);
      return buffer.toString().trimRight();
    }

    final maxEndMs = math.max(
      1.0,
      report.spans.fold<double>(
        report.totalDurationMs,
        (acc, span) => math.max(acc, span.endMs ?? span.startMs),
      ),
    );
    const barWidth = 24;

    for (final span in report.spans) {
      final phaseText = labels.phaseLabelBuilder(span.phase);
      final statusText = labels.statusLabelBuilder(span.status);
      final durationText = span.durationMs != null
          ? labels.durationFormatter(span.durationMs!)
          : labels.notRecordedLabel;
      final bar = _buildWaterfallBar(
        startMs: span.startMs,
        durationMs: span.durationMs ?? 0.0,
        maxEndMs: maxEndMs,
        width: barWidth,
      );
      buffer.writeln(
        '[$phaseText] ${span.name} ($statusText) |$bar| $durationText',
      );
    }

    return buffer.toString().trimRight();
  }

  String _formatOptionalMs(double? ms, TracerExportLabels labels) {
    if (ms == null) return labels.notRecordedLabel;
    return labels.durationFormatter(ms);
  }

  String _buildWaterfallBar({
    required double startMs,
    required double durationMs,
    required double maxEndMs,
    required int width,
  }) {
    final startIdx = ((startMs / maxEndMs) * width).floor().clamp(0, width - 1);
    final spanSlots = math.max(
      1,
      ((durationMs / maxEndMs) * width).round(),
    );
    final endIdx = math.min(width, startIdx + spanSlots);

    final chars = List<String>.filled(width, '.');
    for (var i = startIdx; i < endIdx; i++) {
      chars[i] = '#';
    }
    return chars.join();
  }
}
