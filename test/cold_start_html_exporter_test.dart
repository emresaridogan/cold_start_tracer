import 'dart:convert';

import 'package:cold_start_tracer/cold_start_tracer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ColdStartHtmlExporter', () {
    test(
      'generates self-contained HTML with embedded JSON and escapes XSS',
      () {
        const report = ColdStartReport(
          sessionStartTimestampIso: '2026-12-17T12:00:00.000Z',
          preMainMs: 185.5,
          ttidMs: 95.2,
          ttfdMs: 412.8,
          totalDurationMs: 412.8,
          spans: [
            TraceSpan(
              id: 'span_1',
              name: 'boot </script><img src=x onerror=alert(1)>',
              phase: ColdStartPhase.bootstrap,
              startMs: 10,
              endMs: 60,
              durationMs: 50,
              status: TraceSpanStatus.completed,
              metadata: {'tag': '</script>'},
            ),
          ],
        );

        final html = const ColdStartHtmlExporter().formatReport(
          report,
          title: 'Demo <script>alert(1)</script>',
          budget: const ColdStartBenchmarkBudget(preMainMs: 250),
        );

        expect(html, startsWith('<!DOCTYPE html>'));
        // No external CDN references.
        expect(html, isNot(contains('https://cdn')));
        expect(html, isNot(contains('<link rel="stylesheet"')));
        // Title properly HTML-escaped.
        expect(html, contains('Demo &lt;script&gt;alert(1)&lt;/script&gt;'));
        // Embedded JSON never contains a raw closing script tag.
        final match = RegExp(
          r'<script id="cst-data" type="application/json">([\s\S]*?)</script>',
        ).firstMatch(html);
        expect(match, isNotNull);
        final rawJson = match!.group(1)!;
        expect(rawJson, isNot(contains('</script>')));
        final decoded = jsonDecode(rawJson) as Map<String, Object?>;
        expect(decoded['budgetResult'], isNotNull);
        expect(decoded['benchmark'], isNotNull);
      },
    );

    test('renders basic mode with baseline diff cleanly', () {
      const env = ColdStartEnvironment(
        deviceManufacturer: 'Google',
        deviceModel: 'Pixel 8',
        osVersion: '15',
        apiLevel: 35,
        abi: 'arm64-v8a',
        buildMode: ColdStartBuildMode.release,
        packageName: 'com.example.shop',
      );
      const baseline = ColdStartBenchmarkReport(
        generatedAtIso: '2026-12-16T10:00:00.000Z',
        mode: ColdStartBenchmarkMode.basic,
        environment: env,
        runs: [
          ColdStartRunEntry(
            index: 1,
            launchState: 'COLD',
            osTotalTimeMs: 700,
            osWaitTimeMs: 720,
          ),
        ],
      );
      const current = ColdStartBenchmarkReport(
        generatedAtIso: '2026-12-17T10:00:00.000Z',
        mode: ColdStartBenchmarkMode.basic,
        environment: env,
        runs: [
          ColdStartRunEntry(
            index: 1,
            launchState: 'COLD',
            osTotalTimeMs: 620,
            osWaitTimeMs: 635,
          ),
        ],
      );

      final html = const ColdStartHtmlExporter().formatBenchmark(
        current,
        baseline: baseline,
        includeSpans: false,
      );
      expect(html, contains('Cold Start Report — com.example.shop'));
      expect(html, contains('"mode":"basic"'));
      expect(html, contains('"includeSpans":false'));
      expect(html, contains('"baselineDiff"'));
      expect(html, contains('"trend":"improved"'));
    });
  });
}
