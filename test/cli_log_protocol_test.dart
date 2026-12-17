import 'package:cold_start_tracer/cold_start_tracer.dart';
import 'package:cold_start_tracer/src/cli/cli_log_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CliLogProtocol', () {
    test('encodes and reassembles multi-chunk payloads with logcat noise', () {
      final largePayload =
          '{"spans":[${List.generate(40, (i) => '{"id":"span_$i","name":"step_$i [a:b]","dur":$i}').join(',')}]}';
      final lines = CliLogProtocol.encodeReport(
        event: CliReportEvent.ttfd,
        sequence: 2,
        compactJson: largePayload,
        maxChunkLength: 120,
      );
      expect(lines.length, greaterThan(5));

      final parser = CliLogParser();
      expect(parser.hasSeenStart, isFalse);

      expect(
        parser.feedLine('I/flutter : ${CliLogProtocol.startMarker}\r'),
        isNull,
      );
      expect(parser.hasSeenStart, isTrue);

      CliDecodedReport? decoded;
      for (var i = 0; i < lines.length; i++) {
        // Interleave random application logs between chunks.
        expect(parser.feedLine('I/flutter : normal app log line $i'), isNull);
        final res = parser.feedLine('I/flutter (12345): ${lines[i]}\r');
        if (res != null) decoded = res;
      }

      expect(decoded, isNotNull);
      expect(decoded!.event, CliReportEvent.ttfd);
      expect(decoded.sequence, 2);
      expect(decoded.jsonPayload, largePayload);
    });

    test('ignores incomplete or malformed sequences cleanly', () {
      final parser = CliLogParser();
      expect(parser.feedLine('[COLD_START_TRACER:BEGIN:ttid:1:2]'), isNull);
      expect(
        parser.feedLine('[COLD_START_TRACER:CHUNK:1:0]{"partial":'),
        isNull,
      );
      // Missing chunk 1 -> END must return null.
      expect(parser.feedLine('[COLD_START_TRACER:END:1]'), isNull);
      expect(parser.feedLine('[COLD_START_TRACER:BEGIN:bad:2:1]'), isNull);
    });
  });

  group('ColdStartTracer CLI emission', () {
    test('emits START, TTID and TTFD snapshots when enabled', () {
      final emitted = <String>[];
      final tracer = ColdStartTracer(
        processStartProbe: const _FixedProbe(),
        emitTimelineEvents: false,
        emitCliReports: true,
        cliLogSink: emitted.add,
      );
      addTearDown(tracer.dispose);

      tracer.startSession();
      tracer.traceSync(
        name: 'init_di',
        phase: ColdStartPhase.bootstrap,
        metadata: const {'env': 'prod'},
        action: () => 1,
      );
      tracer.markTtid(spanName: 'first_frame');
      tracer.markTtfd(spanName: 'home_ready');

      final parser = CliLogParser();
      final reports = <CliDecodedReport>[];
      for (final line in emitted) {
        final decoded = parser.feedLine(line);
        if (decoded != null) reports.add(decoded);
      }

      expect(parser.hasSeenStart, isTrue);
      expect(reports, hasLength(2));
      expect(reports[0].event, CliReportEvent.ttid);
      expect(reports[1].event, CliReportEvent.ttfd);

      final finalReport = const ColdStartJsonExporter().fromJsonString(
        reports[1].jsonPayload,
      );
      expect(finalReport.ttidMs, isNotNull);
      expect(finalReport.ttfdMs, isNotNull);
      expect(finalReport.spans.map((s) => s.name), [
        'init_di',
        'first_frame',
        'home_ready',
      ]);
      expect(finalReport.spans.first.metadata, const {'env': 'prod'});
    });

    test('emits nothing when disabled and never throws if sink throws', () {
      final silent = <String>[];
      final disabled = ColdStartTracer(
        processStartProbe: const _FixedProbe(),
        emitTimelineEvents: false,
        emitCliReports: false,
        cliLogSink: silent.add,
      );
      addTearDown(disabled.dispose);
      disabled
        ..startSession()
        ..markTtid()
        ..markTtfd();
      expect(silent, isEmpty);

      final throwing = ColdStartTracer(
        processStartProbe: const _FixedProbe(),
        emitTimelineEvents: false,
        emitCliReports: true,
        cliLogSink: (_) => throw StateError('sink failure'),
      );
      addTearDown(throwing.dispose);
      expect(
        () =>
            throwing
              ..startSession()
              ..markTtid()
              ..markTtfd(),
        returnsNormally,
      );
    });
  });
}

final class _FixedProbe implements ProcessStartProbe {
  const _FixedProbe();

  @override
  ProcessStartInfo read() => ProcessStartInfo(
    startTime: DateTime.now().subtract(const Duration(milliseconds: 150)),
  );
}
