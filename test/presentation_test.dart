import 'package:cold_start_tracer/cold_start_tracer.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('TtfdBoundary marks TTFD once data is ready', (tester) async {
    final tracer = InMemoryColdStartTracer()..startSession();
    final controller = TtfdController(repository: tracer);
    addTearDown(() {
      controller.dispose();
      tracer.dispose();
    });

    Widget build({required bool ready}) => TtfdScope(
      controller: controller,
      child: TtfdBoundary(
        isDataReady: ready,
        spanName: 'home',
        child: const SizedBox(),
      ),
    );

    await tester.pumpWidget(build(ready: false));
    await tester.pump();
    expect(controller.isReady, isFalse);

    await tester.pumpWidget(build(ready: true));
    await tester.pump();
    expect(controller.isReady, isTrue);
    expect(controller.ttfdMs, tracer.getReport().ttfdMs);
    expect(tracer.getReport().spans.single.name, 'home');
  });

  testWidgets('ColdStartTtidObserver waits for first rasterized frame', (
    tester,
  ) async {
    final tracer = InMemoryColdStartTracer()..startSession();
    final observer = ColdStartTtidObserver(repository: tracer);
    addTearDown(() {
      observer.dispose();
      tracer.dispose();
    });

    observer.attach(spanName: 'first_frame');
    // Test binding builds frames but never rasterizes them.
    await tester.pumpWidget(const SizedBox());
    await tester.pump();

    expect(observer.isAttached, isTrue);
    expect(observer.hasMarkedTtid, isFalse);
    expect(tracer.getReport().ttidMs, isNull);
  });
}
