import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_planner/models/study_feedback.dart';
import 'package:smart_study_planner/services/effort_estimator.dart';

StudyFeedback feedback({
  String course = 'MAD',
  int estimated = 60,
  int actual = 90,
  bool accepted = true,
}) {
  return StudyFeedback(
    id: 'feedback1',
    taskId: 'task1',
    courseId: course,
    recommendationAccepted: accepted,
    estimatedMinutes: estimated,
    actualMinutes: actual,
  );
}

void main() {
  final estimator = EffortEstimator();

  group('Personalized effort estimation', () {
    test('No feedback returns empty factors', () {
      expect(estimator.calculateFactors([]), isEmpty);
    });

    test('Actual duration increases effort factor', () {
      final factors = estimator.calculateFactors([feedback()]);

      expect(factors['MAD'], 1.5);
    });

    test('Faster completion reduces effort factor', () {
      final factors = estimator.calculateFactors([feedback(actual: 30)]);

      expect(factors['MAD'], 0.5);
    });

    test('Multiple records are averaged', () {
      final factors = estimator.calculateFactors([
        feedback(actual: 60),
        feedback(actual: 120),
      ]);

      expect(factors['MAD'], 1.5);
    });

    test('Different courses have separate factors', () {
      final factors = estimator.calculateFactors([
        feedback(course: 'MAD', actual: 90),
        feedback(course: 'FCS', actual: 60),
      ]);

      expect(factors['MAD'], 1.5);
      expect(factors['FCS'], 1.0);
    });

    test('Rejected recommendations are ignored', () {
      final factors = estimator.calculateFactors([feedback(accepted: false)]);

      expect(factors, isEmpty);
    });

    test('Invalid durations are ignored', () {
      final factors = estimator.calculateFactors([
        feedback(estimated: 0),
        feedback(actual: 0),
      ]);

      expect(factors, isEmpty);
    });

    test('Extreme ratios are capped', () {
      final factors = estimator.calculateFactors([feedback(actual: 600)]);

      expect(factors['MAD'], 2.0);
    });

    test('Personalized duration uses learned factor', () {
      final result = estimator.predictMinutes(
        estimatedMinutes: 120,
        courseId: 'MAD',
        factors: {'MAD': 1.5},
      );

      expect(result, 180);
    });

    test('Unknown course uses original estimate', () {
      final result = estimator.predictMinutes(
        estimatedMinutes: 60,
        courseId: 'Unknown',
        factors: {},
      );

      expect(result, 60);
    });

    test('Non-finite factors use safe default', () {
      final result = estimator.predictMinutes(
        estimatedMinutes: 60,
        courseId: 'MAD',
        factors: {'MAD': double.nan},
      );

      expect(result, 60);
    });

    test('Invalid prediction duration is rejected', () {
      expect(
        () => estimator.predictMinutes(
          estimatedMinutes: 0,
          courseId: 'MAD',
          factors: {},
        ),
        throwsArgumentError,
      );
    });
  });
}
