import 'dart:convert';

import '../core/cold_start_phase.dart';
import '../core/cold_start_report.dart';
import '../core/trace_span.dart';

/// Exports a [ColdStartReport] in Chrome Trace Event format.
///
/// Open the output in https://ui.perfetto.dev or `chrome://tracing`. Each span
/// gets its own track, so the trace reads as a waterfall. When
/// [ColdStartReport.preMainMs] is known, the timeline starts at process
/// creation and includes a `pre_main` slice.
final class ColdStartTraceEventExporter {
  /// Creates the exporter.
  const ColdStartTraceEventExporter();

  static const int _pid = 1;

  /// Converts [report] to a Trace Event JSON object.
  Map<String, Object?> toJsonMap(ColdStartReport report) {
    final preMainUs = _us(report.preMainMs ?? 0);
    final events = <Map<String, Object?>>[
      _metadata('process_name', 0, 'cold_start_tracer'),
    ];
    var track = 0;
    if (report.preMainMs != null) {
      events
        ..addAll(_track(++track, 'pre_main'))
        ..add(<String, Object?>{
          'name': 'pre_main',
          'cat': 'preMain',
          'ph': 'X',
          'ts': 0,
          'dur': preMainUs,
          'pid': _pid,
          'tid': track,
        });
    }
    for (final span in report.spans) {
      events
        ..addAll(_track(++track, span.name))
        ..add(_spanEvent(span, track, preMainUs));
    }
    return <String, Object?>{'displayTimeUnit': 'ms', 'traceEvents': events};
  }

  /// Converts [report] to a Trace Event JSON string.
  String toJsonString(ColdStartReport report) => jsonEncode(toJsonMap(report));

  Map<String, Object?> _spanEvent(TraceSpan span, int tid, int offsetUs) {
    final isMarker =
        span.phase == ColdStartPhase.ttid || span.phase == ColdStartPhase.ttfd;
    final duration = span.durationMs;
    return <String, Object?>{
      'name': span.name,
      'cat': span.phase.name,
      'ph': isMarker ? 'i' : (duration == null ? 'B' : 'X'),
      if (isMarker) 's': 'g',
      'ts': offsetUs + _us(span.startMs),
      if (!isMarker && duration != null) 'dur': _us(duration),
      'pid': _pid,
      'tid': tid,
      'args': <String, String>{'status': span.status.name, ...span.metadata},
    };
  }

  List<Map<String, Object?>> _track(int tid, String name) => [
    _metadata('thread_name', tid, name),
    <String, Object?>{
      'name': 'thread_sort_index',
      'ph': 'M',
      'pid': _pid,
      'tid': tid,
      'args': <String, int>{'sort_index': tid},
    },
  ];

  Map<String, Object?> _metadata(String kind, int tid, String name) =>
      <String, Object?>{
        'name': kind,
        'ph': 'M',
        'pid': _pid,
        'tid': tid,
        'args': <String, String>{'name': name},
      };

  static int _us(double ms) => (ms * 1000).round();
}
