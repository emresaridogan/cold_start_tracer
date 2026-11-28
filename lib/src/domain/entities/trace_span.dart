import 'cold_start_phase.dart';

/// Lifecycle state of an individual [TraceSpan].
enum TraceSpanStatus {
  running,
  completed,
  failed,
}

/// Immutable trace span recorded during cold start or simulated boot.
final class TraceSpan {
  const TraceSpan({
    required this.id,
    required this.name,
    required this.phase,
    required this.startMs,
    this.endMs,
    this.durationMs,
    required this.status,
    this.metadata = const <String, String>{},
  });

  final String id;
  final String name;
  final ColdStartPhase phase;
  final double startMs;
  final double? endMs;
  final double? durationMs;
  final TraceSpanStatus status;
  final Map<String, String> metadata;

  bool get isCompleted => status != TraceSpanStatus.running;

  TraceSpan copyWith({
    String? id,
    String? name,
    ColdStartPhase? phase,
    double? startMs,
    double? endMs,
    double? durationMs,
    TraceSpanStatus? status,
    Map<String, String>? metadata,
  }) {
    return TraceSpan(
      id: id ?? this.id,
      name: name ?? this.name,
      phase: phase ?? this.phase,
      startMs: startMs ?? this.startMs,
      endMs: endMs ?? this.endMs,
      durationMs: durationMs ?? this.durationMs,
      status: status ?? this.status,
      metadata: metadata ?? this.metadata,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is TraceSpan &&
        other.id == id &&
        other.name == name &&
        other.phase == phase &&
        other.startMs == startMs &&
        other.endMs == endMs &&
        other.durationMs == durationMs &&
        other.status == status &&
        _mapEquals(other.metadata, metadata);
  }

  @override
  int get hashCode => Object.hash(
        id,
        name,
        phase,
        startMs,
        endMs,
        durationMs,
        status,
        Object.hashAll(
          metadata.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );

  static bool _mapEquals(Map<String, String> a, Map<String, String> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }
}
