import 'dart:async';
import 'dart:collection';
import 'dart:developer' as developer;
import 'dart:math' as math;

import '../cli/cli_log_protocol.dart';
import '../export/cold_start_json_exporter.dart';
import '../process_start/process_start_probe.dart';
import 'cold_start_anomaly.dart';
import 'cold_start_phase.dart';
import 'cold_start_report.dart';
import 'trace_span.dart';
import 'tracer_limits.dart';

/// Records cold start spans, TTID and TTFD in a bounded in-memory session.
///
/// Call [startSession] first in `main()`. The first session also reads the OS
/// process start through [ProcessStartProbe] to fill
/// [ColdStartReport.preMainMs]; later sessions are not cold starts and leave it
/// `null`.
///
/// With [emitTimelineEvents], spans also appear in the DevTools Performance
/// view (debug/profile builds; no-op in release).
class ColdStartTracer {
  /// Creates a tracer.
  ///
  /// When the app is compiled with `--dart-define=COLD_START_TRACER_CLI=true`
  /// (or [emitCliReports] is `true`), milestone reports are emitted to
  /// [cliLogSink] (defaults to `print`) so the `cold_start_tracer` CLI can
  /// capture them automatically without extra application code.
  ColdStartTracer({
    ProcessStartProbe processStartProbe = const PlatformProcessStartProbe(),
    int maxSpans = TracerLimits.maxSpanCount,
    bool emitTimelineEvents = true,
    bool? emitCliReports,
    void Function(String line)? cliLogSink,
  }) : _processStartProbe = processStartProbe,
       _maxSpans = math.max(1, maxSpans),
       _emitTimelineEvents = emitTimelineEvents,
       _emitCliReports = emitCliReports ?? _cliEnabledFromEnv,
       _cliLogSink = cliLogSink ?? _defaultCliLogSink;

  static const String _timelineKey = 'cold_start';
  static const bool _cliEnabledFromEnv = bool.fromEnvironment(
    'COLD_START_TRACER_CLI',
  );

  static void _defaultCliLogSink(String line) {
    // ignore: avoid_print
    print(line);
  }

  final Stopwatch _stopwatch = Stopwatch();
  final ProcessStartProbe _processStartProbe;
  final int _maxSpans;
  final bool _emitTimelineEvents;
  final bool _emitCliReports;
  final void Function(String line) _cliLogSink;
  final ListQueue<TraceSpan> _completedSpans = ListQueue<TraceSpan>();
  final Map<String, TraceSpan> _runningSpans = <String, TraceSpan>{};
  final Map<String, developer.TimelineTask> _timelineTasks =
      <String, developer.TimelineTask>{};
  final Set<ColdStartAnomaly> _anomalies = <ColdStartAnomaly>{};
  final StreamController<ColdStartReport> _reportController =
      StreamController<ColdStartReport>.broadcast();

  DateTime _sessionStart = DateTime.now();
  int _lastSpanNumber = 0;
  int _cliSequence = 0;
  int _truncatedCount = 0;
  double? _ttidMs;
  double? _ttfdMs;
  double? _preMainMs;
  bool _hasResolvedPreMain = false;
  bool _hasActiveSession = false;
  bool _isDisposed = false;

  double get _elapsedMs => _stopwatch.elapsedMicroseconds / 1000.0;

  /// Starts a new measurement session; call it as the first line of `main()`.
  void startSession() {
    if (_isDisposed) return;
    _sessionStart = DateTime.now();
    _stopwatch
      ..reset()
      ..start();
    _clearSession();
    _hasActiveSession = true;
    if (!_hasResolvedPreMain) {
      _hasResolvedPreMain = true;
      _resolvePreMainDuration();
    }
    _emitCliStart();
    _emitReport();
  }

  /// Starts a span and returns its id, or an empty id when the span limit is hit.
  String startSpan({
    required String name,
    required ColdStartPhase phase,
    Map<String, String> metadata = const <String, String>{},
  }) {
    if (_isDisposed) return '';
    if (!_hasActiveSession) startSession();
    if (_runningSpans.length >= _maxSpans) {
      _truncatedCount++;
      _emitReport();
      return '';
    }
    final spanName = name.trim().isEmpty ? phase.name : name.trim();
    final id = 'span_${++_lastSpanNumber}';
    final limitedMetadata = _limitMetadata(metadata);

    _runningSpans[id] = TraceSpan(
      id: id,
      name: spanName,
      phase: phase,
      startMs: _elapsedMs,
      status: TraceSpanStatus.running,
      metadata: limitedMetadata,
    );
    if (_emitTimelineEvents) {
      _timelineTasks[id] = developer.TimelineTask(filterKey: _timelineKey)
        ..start(
          spanName,
          arguments: <String, String>{'phase': phase.name, ...limitedMetadata},
        );
    }
    _emitReport();
    return id;
  }

  /// Ends the span with [spanId]; unknown or stale ids are ignored.
  void endSpan(
    String spanId, {
    TraceSpanStatus status = TraceSpanStatus.completed,
  }) {
    if (_isDisposed || spanId.isEmpty) return;
    final running = _runningSpans.remove(spanId);
    if (running == null) return;

    final endMs = math.max(running.startMs, _elapsedMs);
    final completed = running.copyWith(
      endMs: endMs,
      durationMs: endMs - running.startMs,
      status:
          status == TraceSpanStatus.running
              ? TraceSpanStatus.completed
              : status,
    );
    _timelineTasks
        .remove(spanId)
        ?.finish(arguments: <String, String>{'status': completed.status.name});
    _appendCompletedSpan(completed);
    _emitReport();
  }

  /// Measures [action] as a span; failures mark it [TraceSpanStatus.failed] and rethrow.
  T traceSync<T>({
    required String name,
    required ColdStartPhase phase,
    required T Function() action,
    Map<String, String> metadata = const <String, String>{},
  }) {
    final spanId = startSpan(name: name, phase: phase, metadata: metadata);
    try {
      final result = action();
      endSpan(spanId);
      return result;
    } catch (_) {
      endSpan(spanId, status: TraceSpanStatus.failed);
      rethrow;
    }
  }

  /// Measures the async [action] as a span; failures mark it [TraceSpanStatus.failed] and rethrow.
  Future<T> traceAsync<T>({
    required String name,
    required ColdStartPhase phase,
    required Future<T> Function() action,
    Map<String, String> metadata = const <String, String>{},
  }) async {
    final spanId = startSpan(name: name, phase: phase, metadata: metadata);
    try {
      final result = await action();
      endSpan(spanId);
      return result;
    } catch (_) {
      endSpan(spanId, status: TraceSpanStatus.failed);
      rethrow;
    }
  }

  /// Records TTID once, at wall-clock [at] (defaults to now).
  void markTtid({String? spanName, DateTime? at}) {
    if (_isDisposed || _ttidMs != null) return;
    _ttidMs = _recordMilestone(ColdStartPhase.ttid, spanName, at);
    _emitReport();
    _emitCliSnapshot(CliReportEvent.ttid);
  }

  /// Records TTFD once, at wall-clock [at] (defaults to now).
  void markTtfd({String? spanName, DateTime? at}) {
    if (_isDisposed || _ttfdMs != null) return;
    _ttfdMs = _recordMilestone(ColdStartPhase.ttfd, spanName, at);
    _emitReport();
    _emitCliSnapshot(CliReportEvent.ttfd);
  }

  /// Flags the current session as unreliable.
  void markAnomaly(ColdStartAnomaly anomaly) {
    if (_isDisposed || !_anomalies.add(anomaly)) return;
    _emitReport();
  }

  /// Returns the current report snapshot.
  ColdStartReport getReport() {
    final spans = <TraceSpan>[..._completedSpans, ..._runningSpans.values]
      ..sort((a, b) => a.startMs.compareTo(b.startMs));

    var totalDurationMs = math.max(_ttidMs ?? 0, _ttfdMs ?? 0);
    for (final span in spans) {
      totalDurationMs = math.max(totalDurationMs, span.endMs ?? span.startMs);
    }

    return ColdStartReport(
      sessionStartTimestampIso: _sessionStart.toUtc().toIso8601String(),
      ttidMs: _ttidMs,
      ttfdMs: _ttfdMs,
      totalDurationMs: totalDurationMs,
      spans: List<TraceSpan>.unmodifiable(spans),
      preMainMs: _preMainMs,
      anomalies: Set<ColdStartAnomaly>.unmodifiable(_anomalies),
      truncatedCount: _truncatedCount,
    );
  }

  /// Emits a report snapshot after every change.
  Stream<ColdStartReport> watchReport() => _reportController.stream;

  /// Clears the session; [startSession] begins a new one.
  void reset() {
    if (_isDisposed) return;
    _clearSession();
    _hasActiveSession = false;
    _stopwatch.stop();
    _emitReport();
  }

  /// Releases resources and closes [watchReport].
  void dispose() {
    if (_isDisposed) return;
    _clearSession();
    _isDisposed = true;
    _stopwatch.stop();
    unawaited(_reportController.close());
  }

  void _clearSession() {
    for (final task in _timelineTasks.values) {
      task.finish();
    }
    _timelineTasks.clear();
    _completedSpans.clear();
    _runningSpans.clear();
    _anomalies.clear();
    _truncatedCount = 0;
    _ttidMs = null;
    _ttfdMs = null;
    _preMainMs = null;
  }

  void _resolvePreMainDuration() {
    final info = _processStartProbe.read();
    if (info.isPrewarmed) {
      _anomalies.add(ColdStartAnomaly.prewarmed);
      return;
    }
    final processStart = info.startTime;
    if (processStart == null) return;
    final preMainMs = _millisecondsBetween(
      processStart.microsecondsSinceEpoch,
      _sessionStart.microsecondsSinceEpoch,
    );
    if (preMainMs > TracerLimits.maxPreMainMs) {
      _anomalies.add(ColdStartAnomaly.preMainTooLong);
      return;
    }
    _preMainMs = math.max(0, preMainMs);
  }

  /// Records a zero-duration span for TTID or TTFD and returns its session-relative time.
  double _recordMilestone(
    ColdStartPhase phase,
    String? spanName,
    DateTime? at,
  ) {
    if (!_hasActiveSession) startSession();
    final nowMs = _elapsedMs;
    final atMs =
        at == null
            ? nowMs
            : _millisecondsBetween(
              _sessionStart.microsecondsSinceEpoch,
              at.microsecondsSinceEpoch,
            ).clamp(0.0, nowMs).toDouble();
    final name =
        (spanName != null && spanName.trim().isNotEmpty)
            ? spanName.trim()
            : phase.name;
    _appendCompletedSpan(
      TraceSpan(
        id: 'span_${++_lastSpanNumber}',
        name: name,
        phase: phase,
        startMs: atMs,
        endMs: atMs,
        durationMs: 0.0,
        status: TraceSpanStatus.completed,
      ),
    );
    if (_emitTimelineEvents) {
      developer.Timeline.instantSync(
        name,
        arguments: <String, String>{
          'phase': phase.name,
          'ms': atMs.toStringAsFixed(2),
        },
      );
    }
    return atMs;
  }

  static double _millisecondsBetween(int earlierMicros, int laterMicros) =>
      (laterMicros - earlierMicros) / 1000.0;

  void _appendCompletedSpan(TraceSpan span) {
    if (_completedSpans.length >= _maxSpans) {
      _completedSpans.removeFirst();
      _truncatedCount++;
    }
    _completedSpans.addLast(span);
  }

  Map<String, String> _limitMetadata(Map<String, String> source) {
    if (source.isEmpty) return const <String, String>{};
    return Map<String, String>.unmodifiable(
      Map<String, String>.fromEntries(
        source.entries.take(TracerLimits.maxMetadataEntries),
      ),
    );
  }

  void _emitReport() {
    if (_isDisposed || _reportController.isClosed) return;
    _reportController.add(getReport());
  }

  void _emitCliStart() {
    if (!_emitCliReports || _isDisposed) return;
    try {
      _cliLogSink(CliLogProtocol.startMarker);
    } catch (_) {
      // Never throw during app startup.
    }
  }

  void _emitCliSnapshot(CliReportEvent event) {
    if (!_emitCliReports || _isDisposed) return;
    try {
      final compactJson = const ColdStartJsonExporter().toJsonString(
        getReport(),
        pretty: false,
      );
      final lines = CliLogProtocol.encodeReport(
        event: event,
        sequence: ++_cliSequence,
        compactJson: compactJson,
      );
      for (final line in lines) {
        _cliLogSink(line);
      }
    } catch (_) {
      // Never throw during app startup.
    }
  }
}
