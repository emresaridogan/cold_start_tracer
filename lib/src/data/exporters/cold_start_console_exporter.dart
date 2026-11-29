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
    final summary = '${labels.ttidLabel}: ${_formatOptionalMs(report.ttidMs, labels)}'
        '  │  ${labels.ttfdLabel}: ${_formatOptionalMs(report.ttfdMs, labels)}'
        '  │  ${labels.totalLabel}: ${labels.durationFormatter(report.totalDurationMs)}';
    final notices = <String>[
      if (report.truncatedCount > 0)
        labels.truncatedNoticeBuilder(report.truncatedCount),
      if (report.spans.isEmpty) labels.notRecordedLabel,
    ];

    final rows = <List<String>>[
      for (final span in report.spans)
        [
          labels.phaseLabelBuilder(span.phase),
          span.name,
          labels.statusLabelBuilder(span.status),
          span.durationMs != null
              ? labels.durationFormatter(span.durationMs!)
              : labels.notRecordedLabel,
        ],
    ];
    final widths = List<int>.generate(
      4,
      (c) => rows.fold<int>(0, (m, r) => math.max(m, r[c].length)),
    );

    final maxEndMs = math.max(
      1.0,
      report.spans.fold<double>(
        report.totalDurationMs,
        (acc, span) => math.max(acc, span.endMs ?? span.startMs),
      ),
    );
    const barWidth = 24;

    final lines = <String>[];
    for (var i = 0; i < rows.length; i++) {
      final r = rows[i];
      final span = report.spans[i];
      final bar = _buildWaterfallBar(
        startMs: span.startMs,
        durationMs: span.durationMs ?? 0.0,
        maxEndMs: maxEndMs,
        width: barWidth,
      );
      lines.add(
        '${r[0].padRight(widths[0])}  ${r[1].padRight(widths[1])}  '
        '${r[2].padRight(widths[2])}  │$bar│  ${r[3].padLeft(widths[3])}',
      );
    }

    final inner = [
      labels.reportTitle,
      summary,
      ...notices,
      ...lines,
    ].fold<int>(0, (m, l) => math.max(m, l.length));
    String row(String text) => '║ ${text.padRight(inner)} ║';
    final rule = '═' * (inner + 2);

    final buffer = StringBuffer()
      ..writeln('╔$rule╗')
      ..writeln(row(labels.reportTitle))
      ..writeln('╠$rule╣')
      ..writeln(row(summary));
    if (notices.isNotEmpty || lines.isNotEmpty) {
      buffer.writeln('╟${'─' * (inner + 2)}╢');
    }
    for (final line in [...notices, ...lines]) {
      buffer.writeln(row(line));
    }
    buffer.write('╚$rule╝');
    return buffer.toString();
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

    final chars = List<String>.filled(width, '·');
    for (var i = startIdx; i < endIdx; i++) {
      chars[i] = '█';
    }
    return chars.join();
  }
}
