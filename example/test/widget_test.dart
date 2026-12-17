import 'package:cold_start_tracer_example/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('ExampleApp transitions from splash to loaded dashboard', (
    tester,
  ) async {
    await tester.pumpWidget(const ExampleApp());
    expect(find.text('cold_start_tracer'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(find.text('Startup Metrics'), findsOneWidget);
    expect(find.text('Dashboard Item #1'), findsOneWidget);
  });
}
