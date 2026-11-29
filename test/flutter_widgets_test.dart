import 'dart:ui' show FrameTiming;

import 'package:cold_start_tracer/cold_start_tracer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ColdStartTracer tracer;

  setUp(() => tracer = ColdStartTracer()..startSession());
  tearDown(() => tracer.dispose());

  DateTime sessionStart() =>
      DateTime.parse(tracer.getReport().sessionStartTimestampIso);

  // The test binding never rasterizes, so engine timing reports are simulated.
  void reportRasterizedFrame(WidgetTester tester, DateTime wallTime) {
    tester.binding.platformDispatcher.onReportTimings!(<FrameTiming>[
      FrameTiming(
        vsyncStart: 0,
        buildStart: 0,
        buildFinish: 0,
        rasterStart: 0,
        rasterFinish: 0,
        rasterFinishWallTime: wallTime.microsecondsSinceEpoch,
      ),
    ]);
  }

  Widget boundary(TtfdController controller, {required bool ready}) =>
      TtfdScope(
        controller: controller,
        child: TtfdBoundary(
          isDataReady: ready,
          spanName: 'home',
          child: const SizedBox(),
        ),
      );

  testWidgets('TtfdBoundary records TTFD at the raster-finish time', (
    tester,
  ) async {
    final controller = TtfdController(tracer: tracer);
    addTearDown(controller.dispose);

    await tester.pumpWidget(boundary(controller, ready: false));
    expect(controller.isReady, isFalse);

    await tester.pumpWidget(boundary(controller, ready: true));
    expect(controller.isReady, isFalse, reason: 'waits for raster timing');

    reportRasterizedFrame(
      tester,
      sessionStart().add(const Duration(microseconds: 500)),
    );
    expect(controller.isReady, isTrue);
    expect(controller.ttfdMs, closeTo(0.5, 0.001));
    expect(tracer.getReport().spans.single.name, 'home');
  });

  testWidgets('TtfdBoundary falls back to build time without timings', (
    tester,
  ) async {
    final controller = TtfdController(tracer: tracer);
    addTearDown(controller.dispose);

    await tester.pumpWidget(boundary(controller, ready: true));
    await tester.pump(TracerLimits.rasterTimingTimeout);

    expect(controller.isReady, isTrue);
    expect(controller.ttfdMs, tracer.getReport().ttfdMs);
  });

  testWidgets('ColdStartTtidObserver waits for the first rasterized frame', (
    tester,
  ) async {
    final observer = ColdStartTtidObserver(tracer: tracer);
    addTearDown(observer.dispose);

    observer.attach(spanName: 'first_frame');
    await tester.pumpWidget(const SizedBox());
    expect(observer.isWaitingForFirstFrame, isTrue);
    expect(tracer.getReport().ttidMs, isNull);

    reportRasterizedFrame(
      tester,
      sessionStart().add(const Duration(microseconds: 300)),
    );
    expect(observer.hasMarkedTtid, isTrue);
    expect(tracer.getReport().ttidMs, closeTo(0.3, 0.001));
  });

  testWidgets('backgrounding before TTFD flags the report', (tester) async {
    final observer = ColdStartTtidObserver(tracer: tracer);
    addTearDown(observer.dispose);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );

    observer.attach();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);

    expect(tracer.getReport().anomalies, {ColdStartAnomaly.backgrounded});
  });
}
