import '../entities/cold_start_report.dart';
import '../entities/tracer_export_labels.dart';
import '../repositories/cold_start_tracer_repository.dart';

/// Serializer contract implemented by data exporters without coupling domain to I/O.
abstract interface class ColdStartReportFormatter {
  String formatJson(ColdStartReport report);

  String formatConsole(
    ColdStartReport report, {
    required TracerExportLabels labels,
  });
}

/// Produces structured JSON or readable waterfall console output for cold start traces.
final class ExportColdStartReportUseCase {
  const ExportColdStartReportUseCase({
    required this._repository,
    required this._formatter,
  });

  final ColdStartTracerRepository _repository;
  final ColdStartReportFormatter _formatter;

  String exportJson() => _formatter.formatJson(_repository.getReport());

  String exportConsole({required TracerExportLabels labels}) {
    return _formatter.formatConsole(_repository.getReport(), labels: labels);
  }
}
