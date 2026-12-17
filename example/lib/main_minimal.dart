import 'dart:async';

import 'package:cold_start_tracer/cold_start_tracer.dart';
import 'package:flutter/material.dart';

/// Minimal TTID + TTFD entry point with ZERO custom span names.
///
/// Run with:
///   dart run cold_start_tracer -t lib/main_minimal.dart --no-spans
const int _simulatedDelayMs = int.fromEnvironment(
  'SIMULATED_DELAY_MS',
  defaultValue: 300,
);

final tracer = ColdStartTracer();

void main() {
  tracer.startSession();
  WidgetsFlutterBinding.ensureInitialized();
  ColdStartTtidObserver(tracer: tracer).attach();
  runApp(const MinimalApp());
}

class MinimalApp extends StatefulWidget {
  const MinimalApp({super.key});

  @override
  State<MinimalApp> createState() => _MinimalAppState();
}

class _MinimalAppState extends State<MinimalApp> {
  late final TtfdController _ttfdController = TtfdController(tracer: tracer);
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _ttfdController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    await Future<void>.delayed(const Duration(milliseconds: _simulatedDelayMs));
    if (!mounted) return;
    setState(() => _ready = true);
    _ttfdController.markReady();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home:
          _ready
              ? const Scaffold(
                body: Center(
                  child: Text(
                    'Home Screen Ready',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
                  ),
                ),
              )
              : const Scaffold(
                backgroundColor: Color(0xFF0F172A),
                body: Center(child: CircularProgressIndicator()),
              ),
    );
  }
}
