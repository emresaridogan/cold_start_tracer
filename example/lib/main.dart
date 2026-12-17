import 'dart:async';

import 'package:cold_start_tracer/cold_start_tracer.dart';
import 'package:flutter/material.dart';

/// Configurable startup work delay for simulating Before vs After builds:
///   flutter build apk --release --dart-define=SIMULATED_DELAY_MS=1800
///   flutter build apk --release --dart-define=SIMULATED_DELAY_MS=300
const int _simulatedDelayMs = int.fromEnvironment(
  'SIMULATED_DELAY_MS',
  defaultValue: 300,
);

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
  if (!report.isReliable) return;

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
  ColdStartReport _report = tracer.getReport();
  StreamSubscription<ColdStartReport>? _reportSub;

  @override
  void initState() {
    super.initState();
    _reportSub = tracer.watchReport().listen((report) {
      if (mounted) setState(() => _report = report);
    });
    unawaited(_bootstrapAndLoadFeed());
  }

  @override
  void dispose() {
    unawaited(_reportSub?.cancel());
    _ttfdController.dispose();
    super.dispose();
  }

  Future<void> _bootstrapAndLoadFeed() async {
    await tracer.traceAsync(
      name: 'bootstrap_config',
      phase: ColdStartPhase.bootstrap,
      metadata: const {'env': 'example'},
      action: () => Future<void>.delayed(const Duration(milliseconds: 40)),
    );

    final items = await tracer.traceAsync(
      name: 'load_feed',
      phase: ColdStartPhase.custom,
      metadata: <String, String>{'delayMs': '$_simulatedDelayMs'},
      action:
          () => Future<List<String>>.delayed(
            const Duration(milliseconds: _simulatedDelayMs),
            () => [for (var i = 1; i <= 12; i++) 'Dashboard Item #$i'],
          ),
    );
    if (mounted) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorSchemeSeed: const Color(0xFF0F766E),
        useMaterial3: true,
      ),
      home: TtfdScope(
        controller: _ttfdController,
        child: TtfdBoundary(
          isDataReady: items != null,
          spanName: 'feed_ttfd',
          child:
              items == null
                  ? const _LaunchSplashView()
                  : _LoadedDashboardView(items: items, report: _report),
        ),
      ),
    );
  }
}

/// Visually distinct loading splash so filmstrip and Visual TTFD detect the
/// exact transition to the loaded dashboard.
class _LaunchSplashView extends StatelessWidget {
  const _LaunchSplashView();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: Color(0xFF0F172A),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.speed_rounded, size: 64, color: Color(0xFF2DD4BF)),
            SizedBox(height: 16),
            Text(
              'cold_start_tracer',
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w700,
              ),
            ),
            SizedBox(height: 24),
            SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Color(0xFF2DD4BF),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadedDashboardView extends StatelessWidget {
  const _LoadedDashboardView({required this.items, required this.report});

  final List<String> items;
  final ColdStartReport report;

  String _fmt(double? ms) => ms == null ? '—' : '${ms.toStringAsFixed(1)} ms';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('cold_start_tracer'),
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Startup Metrics',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _MetricChip('Pre-main', _fmt(report.preMainMs)),
                      _MetricChip(
                        'Cold TTID',
                        _fmt(report.ttidFromProcessStartMs ?? report.ttidMs),
                      ),
                      _MetricChip(
                        'Cold TTFD',
                        _fmt(report.ttfdFromProcessStartMs ?? report.ttfdMs),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          for (final item in items)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.check)),
                title: Text(item),
                subtitle: const Text('Loaded after cold start'),
              ),
            ),
        ],
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
