import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_planner/main.dart';

void main() {
  testWidgets('Smart Study Planner app loads',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const SmartStudyPlannerApp(),
    );

    expect(find.text('Smart Study Planner'), findsOneWidget);
  });
}