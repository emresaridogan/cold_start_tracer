import 'dart:async';
import 'dart:collection';
import 'dart:developer' as developer;
import 'dart:math' as math;

import '../../domain/constants/tracer_limits.dart';
import '../../domain/entities/cold_start_anomaly.dart';
import '../../domain/entities/cold_start_phase.dart';
import '../../domain/entities/cold_start_report.dart';
import '../../domain/entities/trace_span.dart';
import '../../domain/repositories/cold_start_tracer_repository.dart';
import '../../domain/repositories/process_start_probe.dart';
import '../clocks/monotonic_clock.dart';
import '../probes/platform_process_start_probe.dart';

/// Bounded in-memory [ColdStartTracerRepository] using a monotonic [Stopwatch].
///
/// The first [startSession] also reads the OS process start through
/// [ProcessStartProbe] to fill [ColdStartReport.preMainMs]; later sessions are
/// not cold starts and leave it `null`.
///
/// With [emitTimelineEvents], spans also appear in the DevTools Performance
/// view (debug/profile builds; no-op in release).
final class InMemoryColdStartTracer implements ColdStartTracerRepository {
  /// Creates a tracer.
  InMemoryColdStartTracer({
    MonotonicClock? clock,
    ProcessStartProbe processStartProbe = const PlatformProcessStartProbe(),
    int maxSpans = TracerLimits.maxSpanCount,
    bool emitTimelineEvents = true,
  }) : _clock = clock ?? MonotonicClock(),
       _processStartProbe = processStartProbe,
       _maxSpans = math.max(1, maxSpans),
       _emitTimelineEvents = emitTimelineEvents;

  final MonotonicClock _clock;
  final ProcessStartProbe _processStartProbe;
  final int _maxSpans;
  final bool _emitTimelineEvents;
  final ListQueue<TraceSpan> _spans = ListQueue<TraceSpan>();
  final Map<String, TraceSpan> _activeSpans = <String, TraceSpan>{};
  final Map<String, developer.TimelineTask> _timelineTasks =
      <String, developer.TimelineTask>{};
  final Set<ColdStartAnomaly> _anomalies = <ColdStartAnomaly>{};
  final StreamController<ColdStartReport> _controller =
      StreamController<ColdStartReport>.broadcast();

  DateTime _sessionStart = DateTime.now();
  int _nextSpanSeq = 0;
  int _truncatedCount = 0;
  double? _ttidMs;
  double? _ttfdMs;
  double? _preMainMs;
  bool _hasReadProcessStart = false;
  bool _sessionStarted = false;
  bool _isDisposed = false;

  @override
  void startSession() {
    if (_isDisposed) return;
    _sessionStart = DateTime.now();
    _clock.restart();
    _clearSession();
    _sessionStarted = true;
    if (!_hasReadProcessStart) {
      _hasReadProcessStart = true;
      _readPreMain();
    }
    _emitReport();
  }

  @override
  String startSpan({
    required String name,
    required ColdStartPhase phase,
    Map<String, String> metadata = const <String, String>{},
  }) {
    if (_isDisposed) return '';
    if (!_sessionStarted) {
      startSession();
    }
    if (_activeSpans.length >= _maxSpans) {
      _truncatedCount++;
      _emitReport();
      return '';
    }
    final sanitizedName = name.trim().isEmpty ? phase.name : name.trim();
    final id = 'span_${++_nextSpanSeq}';
    final startMs = _clock.elapsedMilliseconds;
    final trimmedMetadata = _sanitizeMetadata(metadata);

    final span = TraceSpan(
      id: id,
      name: sanitizedName,
      phase: phase,
      startMs: startMs,
      status: TraceSpanStatus.running,
      metadata: trimmedMetadata,
    );
    _activeSpans[id] = span;
    if (_emitTimelineEvents) {
      _timelineTasks[id] = developer.TimelineTask(filterKey: _timelineKey)
        ..start(
          sanitizedName,
          arguments: <String, String>{'phase': phase.name, ...trimmedMetadata},
        );
    }
    _emitReport();
    return id;
  }

  @override
  void endSpan(
    String spanId, {
    TraceSpanStatus status = TraceSpanStatus.completed,
  }) {
    if (_isDisposed || spanId.isEmpty) return;
    final active = _activeSpans.remove(spanId);
    if (active == null) return;

    final endMs = math.max(active.startMs, _clock.elapsedMilliseconds);
    final completed = active.copyWith(
      endMs: endMs,
      durationMs: endMs - active.startMs,
      status:
          status == TraceSpanStatus.running
              ? TraceSpanStatus.completed
              : status,
    );
    _timelineTasks
        .remove(spanId)
        ?.finish(arguments: <String, String>{'status': completed.status.name});
    _appendSpan(completed);
    _emitReport();
  }

  @override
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

  @override
  Future<T> traceAsync<T>({
    required String name,
    required ColdStartPhase phase,
    required Future<T> Function() action,
    Map<String, String> metadata = const <String, String>{},
  }) async {
    final spanId = startSpan(name: name, phase: phase, metadata: metadata);
    try {
      final result = await action();
      endSpan(spanId, status: TraceSpanStatus.completed);
      return result;
    } catch (_) {
      endSpan(spanId, status: TraceSpanStatus.failed);
      rethrow;
    }
  }

  @override
  void markTtid({String? spanName, DateTime? at}) {
    if (_isDisposed || _ttidMs != null) return;
    _ttidMs = _markInstant(ColdStartPhase.ttid, spanName, at);
    _emitReport();
  }

  @override
  void markTtfd({String? spanName, DateTime? at}) {
    if (_isDisposed || _ttfdMs != null) return;
    _ttfdMs = _markInstant(ColdStartPhase.ttfd, spanName, at);
    _emitReport();
  }

  @override
  void markAnomaly(ColdStartAnomaly anomaly) {
    if (_isDisposed || !_anomalies.add(anomaly)) return;
    _emitReport();
  }

  @override
  ColdStartReport getReport() {
    final combined = <TraceSpan>[..._spans, ..._activeSpans.values]
      ..sort((a, b) => a.startMs.compareTo(b.startMs));

    var maxEnd = 0.0;
    for (final span in combined) {
      maxEnd = math.max(maxEnd, span.endMs ?? span.startMs);
    }
    if (_ttidMs != null) {
      maxEnd = math.max(maxEnd, _ttidMs!);
    }
    if (_ttfdMs != null) {
      maxEnd = math.max(maxEnd, _ttfdMs!);
    }

    return ColdStartReport(
      sessionStartTimestampIso: _sessionStart.toUtc().toIso8601String(),
      ttidMs: _ttidMs,
      ttfdMs: _ttfdMs,
      totalDurationMs: maxEnd,
      spans: List<TraceSpan>.unmodifiable(combined),
      preMainMs: _preMainMs,
      anomalies: Set<ColdStartAnomaly>.unmodifiable(_anomalies),
      truncatedCount: _truncatedCount,
    );
  }

  @override
  Stream<ColdStartReport> watchReport() => _controller.stream;

  @override
  void reset() {
    if (_isDisposed) return;
    _clearSession();
    _sessionStarted = false;
    _clock.stop();
    _emitReport();
  }

  /// Releases resources and closes [watchReport].
  void dispose() {
    if (_isDisposed) return;
    _clearSession();
    _isDisposed = true;
    _clock.stop();
    unawaited(_controller.close());
  }

  static const String _timelineKey = 'cold_start';

  void _clearSession() {
    for (final task in _timelineTasks.values) {
      task.finish();
    }
    _timelineTasks.clear();
    _spans.clear();
    _activeSpans.clear();
    _anomalies.clear();
    _truncatedCount = 0;
    _ttidMs = null;
    _ttfdMs = null;
    _preMainMs = null;
  }

  void _readPreMain() {
    final info = _processStartProbe.read();
    if (info.isPrewarmed) {
      _anomalies.add(ColdStartAnomaly.prewarmed);
      return;
    }
    final processStart = info.startTime;
    if (processStart == null) return;
    final preMainMs = _msSinceEpochUs(
      _sessionStart.microsecondsSinceEpoch,
      processStart.microsecondsSinceEpoch,
    );
    if (preMainMs > TracerLimits.maxPreMainMs) {
      _anomalies.add(ColdStartAnomaly.preMainTooLong);
      return;
    }
    _preMainMs = math.max(0, preMainMs);
  }

  double _markInstant(ColdStartPhase phase, String? spanName, DateTime? at) {
    if (!_sessionStarted) {
      startSession();
    }
    final nowMs = _clock.elapsedMilliseconds;
    final atMs =
        at == null
            ? nowMs
            : _msSinceEpochUs(
              at.microsecondsSinceEpoch,
              _sessionStart.microsecondsSinceEpoch,
            ).clamp(0.0, nowMs).toDouble();
    final name =
        (spanName != null && spanName.trim().isNotEmpty)
            ? spanName.trim()
            : phase.name;
    _appendSpan(
      TraceSpan(
        id: 'span_${++_nextSpanSeq}',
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

  static double _msSinceEpochUs(int laterUs, int earlierUs) =>
      (laterUs - earlierUs) / 1000.0;

  void _appendSpan(TraceSpan span) {
    if (_spans.length >= _maxSpans) {
      _spans.removeFirst();
      _truncatedCount++;
    }
    _spans.addLast(span);
  }

  Map<String, String> _sanitizeMetadata(Map<String, String> source) {
    if (source.isEmpty) return const <String, String>{};
    final result = <String, String>{};
    for (final entry in source.entries.take(TracerLimits.maxMetadataEntries)) {
      result[entry.key] = entry.value;
    }
    return Map<String, String>.unmodifiable(result);
  }

  void _emitReport() {
    if (_isDisposed || _controller.isClosed) return;
    _controller.add(getReport());
  }
}
