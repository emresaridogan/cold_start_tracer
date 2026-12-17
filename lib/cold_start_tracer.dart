/// Pure Dart cold start, TTID and TTFD tracing for Flutter: true process-start
/// timing without native code, raster-accurate frames, custom span waterfalls,
/// Perfetto export and CI budgets.
///
/// * **Pre-main**: OS process creation to `startSession()`.
/// * **TTID**: Time To Initial Display, the first rasterized frame.
/// * **TTFD**: Time To Full Display, the first frame showing full content.
library;

export 'src/core/cold_start_anomaly.dart';
export 'src/core/cold_start_budget.dart';
export 'src/core/cold_start_phase.dart';
export 'src/core/cold_start_report.dart';
export 'src/core/cold_start_tracer.dart';
export 'src/core/trace_span.dart';
export 'src/core/tracer_limits.dart';
export 'src/export/cold_start_benchmark_report.dart';
export 'src/export/cold_start_comparison_html_exporter.dart';
export 'src/export/cold_start_comparison_report.dart';
export 'src/export/cold_start_console_exporter.dart';
export 'src/export/cold_start_html_exporter.dart';
export 'src/export/cold_start_json_exporter.dart';
export 'src/export/cold_start_trace_event_exporter.dart';
export 'src/export/tracer_export_labels.dart';
export 'src/flutter/cold_start_ttid_observer.dart';
export 'src/flutter/ttfd_boundary.dart';
export 'src/flutter/ttfd_controller.dart';
export 'src/flutter/ttfd_scope.dart';
export 'src/process_start/process_start_probe.dart';
