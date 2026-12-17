import 'dart:math' as math;

/// Milestone event emitted by `ColdStartTracer` when CLI reporting is active.
enum CliReportEvent {
  /// Emitted when Time To Initial Display is recorded.
  ttid,

  /// Emitted when Time To Full Display is recorded.
  ttfd,
}

/// A complete report payload reassembled from framed CLI log lines.
final class CliDecodedReport {
  /// Creates a decoded report frame.
  const CliDecodedReport({
    required this.event,
    required this.sequence,
    required this.jsonPayload,
  });

  /// Milestone that triggered the emission.
  final CliReportEvent event;

  /// Monotonically increasing emission sequence number within a process.
  final int sequence;

  /// Reassembled compact JSON string representing a `ColdStartReport`.
  final String jsonPayload;
}

/// Chunked log framing protocol shared by `ColdStartTracer` and the CLI runner.
///
/// Android `logcat` truncates long lines (~1–4 KB depending on engine and API
/// level). Splitting compact JSON into <=700-character chunks allows reports
/// with many spans to arrive intact even when other application logs interleave.
final class CliLogProtocol {
  const CliLogProtocol._();

  /// Common marker prefix searched anywhere on a log line.
  static const String prefix = '[COLD_START_TRACER:';

  /// Lightweight signal emitted on `startSession()` for fast full/basic detection.
  static const String startMarker = '[COLD_START_TRACER:START]';

  /// Default maximum payload characters per chunk line.
  static const int defaultMaxChunkLength = 700;

  /// Encodes [compactJson] into framed single-line log messages.
  static List<String> encodeReport({
    required CliReportEvent event,
    required int sequence,
    required String compactJson,
    int maxChunkLength = defaultMaxChunkLength,
  }) {
    final chunkSize = math.max(32, maxChunkLength);
    final sanitized = compactJson
        .replaceAll('\r', r'\r')
        .replaceAll('\n', r'\n');
    final totalChunks =
        sanitized.isEmpty
            ? 1
            : ((sanitized.length + chunkSize - 1) ~/ chunkSize);

    final lines = <String>[
      '${prefix}BEGIN:${event.name}:$sequence:$totalChunks]',
    ];
    if (sanitized.isEmpty) {
      lines.add('${prefix}CHUNK:$sequence:0]');
    } else {
      for (var index = 0; index < totalChunks; index++) {
        final start = index * chunkSize;
        final end = math.min(start + chunkSize, sanitized.length);
        final chunk = sanitized.substring(start, end);
        lines.add('${prefix}CHUNK:$sequence:$index]$chunk');
      }
    }
    lines.add('${prefix}END:$sequence]');
    return lines;
  }
}

/// Stateful streaming parser for lines produced by [CliLogProtocol].
final class CliLogParser {
  final Map<int, _PendingFrame> _pending = <int, _PendingFrame>{};
  bool _hasSeenStart = false;

  /// Whether at least one tracer marker (`START` or `BEGIN`) has been observed.
  bool get hasSeenStart => _hasSeenStart;

  /// Clears parser state between runs.
  void reset() {
    _pending.clear();
    _hasSeenStart = false;
  }

  /// Feeds one log line and returns a [CliDecodedReport] when a frame completes.
  CliDecodedReport? feedLine(String rawLine) {
    final line =
        rawLine.endsWith('\r')
            ? rawLine.substring(0, rawLine.length - 1)
            : rawLine;
    final markerIndex = line.indexOf(CliLogProtocol.prefix);
    if (markerIndex < 0) return null;

    final body = line.substring(markerIndex + CliLogProtocol.prefix.length);
    if (body.startsWith('START]')) {
      _hasSeenStart = true;
      return null;
    }

    if (body.startsWith('BEGIN:')) {
      _parseBegin(body);
      return null;
    }

    if (body.startsWith('CHUNK:')) {
      _parseChunk(body);
      return null;
    }

    if (body.startsWith('END:')) {
      return _parseEnd(body);
    }

    return null;
  }

  void _parseBegin(String body) {
    final closeIdx = body.indexOf(']');
    if (closeIdx < 0) return;
    final parts = body.substring('BEGIN:'.length, closeIdx).split(':');
    if (parts.length != 3) return;

    final event = _parseEvent(parts[0]);
    final sequence = int.tryParse(parts[1]);
    final totalChunks = int.tryParse(parts[2]);
    if (event == null ||
        sequence == null ||
        totalChunks == null ||
        totalChunks < 1 ||
        totalChunks > 4096) {
      return;
    }

    _hasSeenStart = true;
    _pending[sequence] = _PendingFrame(
      event: event,
      sequence: sequence,
      totalChunks: totalChunks,
    );
  }

  void _parseChunk(String body) {
    final closeIdx = body.indexOf(']');
    if (closeIdx < 0) return;
    final parts = body.substring('CHUNK:'.length, closeIdx).split(':');
    if (parts.length != 2) return;

    final sequence = int.tryParse(parts[0]);
    final index = int.tryParse(parts[1]);
    if (sequence == null || index == null || index < 0) return;

    final frame = _pending[sequence];
    if (frame == null || index >= frame.totalChunks) return;

    final payload = body.substring(closeIdx + 1);
    frame.chunks[index] = payload;
  }

  CliDecodedReport? _parseEnd(String body) {
    final closeIdx = body.indexOf(']');
    if (closeIdx < 0) return null;
    final sequence = int.tryParse(body.substring('END:'.length, closeIdx));
    if (sequence == null) return null;

    final frame = _pending.remove(sequence);
    if (frame == null || frame.chunks.length != frame.totalChunks) return null;

    final buffer = StringBuffer();
    for (var i = 0; i < frame.totalChunks; i++) {
      final chunk = frame.chunks[i];
      if (chunk == null) return null;
      buffer.write(chunk);
    }

    return CliDecodedReport(
      event: frame.event,
      sequence: frame.sequence,
      jsonPayload: buffer.toString(),
    );
  }

  static CliReportEvent? _parseEvent(String raw) {
    for (final value in CliReportEvent.values) {
      if (value.name == raw) return value;
    }
    return null;
  }
}

final class _PendingFrame {
  _PendingFrame({
    required this.event,
    required this.sequence,
    required this.totalChunks,
  });

  final CliReportEvent event;
  final int sequence;
  final int totalChunks;
  final Map<int, String> chunks = <int, String>{};
}
