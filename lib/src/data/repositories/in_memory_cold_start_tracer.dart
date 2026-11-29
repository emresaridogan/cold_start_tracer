import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import '../../domain/constants/tracer_limits.dart';
import '../../domain/entities/cold_start_phase.dart';
import '../../domain/entities/cold_start_report.dart';
import '../../domain/entities/trace_span.dart';
import '../../domain/repositories/cold_start_tracer_repository.dart';
import '../clocks/monotonic_clock.dart';

/// Bounded in-memory [ColdStartTracerRepository] using a monotonic [Stopwatch].
final class InMemoryColdStartTracer implements ColdStartTracerRepository {
  InMemoryColdStartTracer({
    MonotonicClock? clock,
    int maxSpans = TracerLimits.maxSpanCount,
  }) : _clock = clock ?? MonotonicClock(),
       _maxSpans = math.max(1, maxSpans);

  final MonotonicClock _clock;
  final int _maxSpans;
  final ListQueue<TraceSpan> _spans = ListQueue<TraceSpan>();
  final Map<String, TraceSpan> _activeSpans = <String, TraceSpan>{};
  final StreamController<ColdStartReport> _controller =
      StreamController<ColdStartReport>.broadcast();

  String _sessionStartIso = DateTime.now().toUtc().toIso8601String();
  int _nextSpanSeq = 0;
  int _truncatedCount = 0;
  double? _ttidMs;
  double? _ttfdMs;
  bool _sessionStarted = false;
  bool _isDisposed = false;

  @override
  void startSession() {
    if (_isDisposed) return;
    _sessionStartIso = DateTime.now().toUtc().toIso8601String();
    _spans.clear();
    _activeSpans.clear();
    _truncatedCount = 0;
    _ttidMs = null;
    _ttfdMs = null;
    _sessionStarted = true;
    _clock.restart();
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
      status: status == TraceSpanStatus.running
          ? TraceSpanStatus.completed
          : status,
    );
    _appendSpan(completed);
    _emitReport();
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
  void markTtid({String? spanName}) {
    if (_isDisposed || _ttidMs != null) return;
    if (!_sessionStarted) {
      startSession();
    }
    final nowMs = _clock.elapsedMilliseconds;
    _ttidMs = nowMs;
    _appendSpan(
      TraceSpan(
        id: 'span_${++_nextSpanSeq}',
        name: (spanName != null && spanName.trim().isNotEmpty)
            ? spanName.trim()
            : ColdStartPhase.ttid.name,
        phase: ColdStartPhase.ttid,
        startMs: nowMs,
        endMs: nowMs,
        durationMs: 0.0,
        status: TraceSpanStatus.completed,
      ),
    );
    _emitReport();
  }

  @override
  void markTtfd({String? spanName}) {
    if (_isDisposed || _ttfdMs != null) return;
    if (!_sessionStarted) {
      startSession();
    }
    final nowMs = _clock.elapsedMilliseconds;
    _ttfdMs = nowMs;
    _appendSpan(
      TraceSpan(
        id: 'span_${++_nextSpanSeq}',
        name: (spanName != null && spanName.trim().isNotEmpty)
            ? spanName.trim()
            : ColdStartPhase.ttfd.name,
        phase: ColdStartPhase.ttfd,
        startMs: nowMs,
        endMs: nowMs,
        durationMs: 0.0,
        status: TraceSpanStatus.completed,
      ),
    );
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
      processStartTimestampIso: _sessionStartIso,
      ttidMs: _ttidMs,
      ttfdMs: _ttfdMs,
      totalDurationMs: maxEnd,
      spans: List<TraceSpan>.unmodifiable(combined),
      truncatedCount: _truncatedCount,
    );
  }

  @override
  Stream<ColdStartReport> watchReport() => _controller.stream;

  @override
  void reset() {
    if (_isDisposed) return;
    _spans.clear();
    _activeSpans.clear();
    _truncatedCount = 0;
    _ttidMs = null;
    _ttfdMs = null;
    _sessionStarted = false;
    _clock.stop();
    _emitReport();
  }

  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _clock.stop();
    _activeSpans.clear();
    _spans.clear();
    unawaited(_controller.close());
  }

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
