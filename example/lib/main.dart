import 'dart:async';

import 'package:cold_start_tracer/cold_start_tracer.dart';
import 'package:flutter/material.dart';

final tracer = ColdStartTracer();

void main() {
  // First line: pre-main is measured up to here, everything else from here.
  tracer.startSession();
  tracer.traceSync(
    name: 'flutter_binding',
    phase: ColdStartPhase.binding,
    action: WidgetsFlutterBinding.ensureInitialized,
  );
  ColdStartTtidObserver(tracer: tracer).attach(spanName: 'first_frame');

  unawaited(
    tracer
        .watchReport()
        .firstWhere((report) => report.ttfdMs != null)
        .then(_onStartupComplete),
  );
  runApp(const ExampleApp());
}

void _onStartupComplete(ColdStartReport report) {
  debugPrint(
    const ColdStartConsoleExporter().format(
      report,
      labels: const TracerExportLabels.en(),
    ),
  );
  // Prewarmed or backgrounded launches would skew your percentiles.
  if (!report.isReliable) return;

  // Forward to any backend, e.g. analytics.logEvent('cold_start', json).
  final json = const ColdStartJsonExporter().toJsonMap(report);
  debugPrint('cold_start event: $json');

  const budget = ColdStartBudget(
    ttidFromProcessStartMs: 1500,
    ttfdFromProcessStartMs: 2500,
  );
  for (final violation in budget.evaluate(report)) {
    debugPrint('Startup budget exceeded: $violation');
  }
}

class ExampleApp extends StatefulWidget {
  const ExampleApp({super.key});

  @override
  State<ExampleApp> createState() => _ExampleAppState();
}

class _ExampleAppState extends State<ExampleApp> {
  late final TtfdController _ttfdController = TtfdController(tracer: tracer);
  List<String>? _items;

  @override
  void initState() {
    super.initState();
    unawaited(_loadFeed());
  }

  @override
  void dispose() {
    _ttfdController.dispose();
    super.dispose();
  }

  Future<void> _loadFeed() async {
    final items = await tracer.traceAsync(
      name: 'load_feed',
      phase: ColdStartPhase.custom,
      metadata: const {'source': 'demo'},
      action:
          () => Future.delayed(
            const Duration(milliseconds: 300),
            () => [for (var i = 1; i <= 20; i++) 'Item $i'],
          ),
    );
    if (mounted) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('cold_start_tracer')),
        body: TtfdScope(
          controller: _ttfdController,
          child: TtfdBoundary(
            isDataReady: items != null,
            spanName: 'feed_ttfd',
            child:
                items == null
                    ? const Center(child: CircularProgressIndicator())
                    : ListView(
                      children: [
                        for (final item in items) ListTile(title: Text(item)),
                      ],
                    ),
          ),
        ),
      ),
    );
  }
}
