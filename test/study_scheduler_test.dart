import 'package:flutter_test/flutter_test.dart';

import 'package:smart_study_planner/models/study_task.dart';
import 'package:smart_study_planner/services/study_scheduler.dart';
import 'package:smart_study_planner/services/adaptive_scheduler.dart';

void main() {
  final now = DateTime(2026, 12, 13, 9);

  final baseline = StudyScheduler();
  final adaptive = AdaptiveScheduler();

  StudyTaskRecord task({
    required String id,
    int days = 1,
    int minutes = 60,
    int importance = 2,
    String difficulty = 'Medium',
    String status = 'pending',
    String courseId = 'MAD',
  }) {
    return StudyTaskRecord(
      id: id,
      title: 'Task $id',
      courseId: courseId,
      dueAt: now.add(Duration(days: days)),
      estimatedMinutes: minutes,
      difficulty: difficulty,
      importance: importance,
      status: status,
    );
  }

  group('Baseline scheduler', () {
    test('1. Generates a normal study schedule', () {
      final result = baseline.generateBaseline(
        tasks: [
          task(id: 'A'),
          task(id: 'B'),
        ],
        availableMinutes: 180,
        now: now,
      );

      expect(result.blocks.length, 2);
      expect(result.scheduledMinutes, 120);
      expect(result.remainingMinutes, 60);
      expect(result.isFeasible, isTrue);
    });

    test('2. Prioritizes overdue tasks', () {
      final result = baseline.generateBaseline(
        tasks: [
          task(id: 'A', days: 7),
          task(id: 'B', days: -1),
        ],
        availableMinutes: 120,
        now: now,
      );

      expect(result.blocks.first.taskId, 'B');
    });

    test('3. Prioritizes higher importance', () {
      final result = baseline.generateBaseline(
        tasks: [
          task(id: 'A', importance: 1),
          task(id: 'B', importance: 3),
        ],
        availableMinutes: 120,
        now: now,
      );

      expect(result.blocks.first.taskId, 'B');
    });

    test('4. Respects insufficient study time', () {
      final result = baseline.generateBaseline(
        tasks: [
          task(id: 'A', minutes: 120),
          task(id: 'B', minutes: 90),
        ],
        availableMinutes: 45,
        now: now,
      );

      expect(result.scheduledMinutes, 45);
      expect(result.isFeasible, isTrue);
    });

    test('5. Handles zero available minutes', () {
      final result = baseline.generateBaseline(
        tasks: [task(id: 'A')],
        availableMinutes: 0,
        now: now,
      );

      expect(result.blocks, isEmpty);
      expect(result.scheduledMinutes, 0);
    });

    test('6. Excludes completed tasks', () {
      final result = baseline.generateBaseline(
        tasks: [
          task(id: 'A', status: 'completed'),
          task(id: 'B'),
        ],
        availableMinutes: 180,
        now: now,
      );

      expect(result.blocks.length, 1);
      expect(result.blocks.first.taskId, 'B');
    });

    test('7. Handles an empty task list', () {
      final result = baseline.generateBaseline(
        tasks: [],
        availableMinutes: 180,
        now: now,
      );

      expect(result.blocks, isEmpty);
      expect(result.remainingMinutes, 180);
    });

    test('8. Rejects invalid availability', () {
      expect(
        () => baseline.generateBaseline(
          tasks: [task(id: 'A')],
          availableMinutes: -10,
          now: now,
        ),
        throwsArgumentError,
      );
    });
  });

  group('Adaptive scheduler', () {
    test('9. Generates a feasible adaptive plan', () {
      final result = adaptive.generateAdaptive(
        tasks: [
          task(id: 'A', minutes: 90),
          task(id: 'B', minutes: 60),
          task(id: 'C', minutes: 120),
        ],
        availableMinutes: 180,
        now: now,
      );

      expect(result.method, 'adaptive');
      expect(result.scheduledMinutes, 180);
      expect(result.isFeasible, isTrue);
    });

    test('10. Adjusts duration using effort history', () {
      final result = adaptive.generateAdaptive(
        tasks: [task(id: 'A', minutes: 60)],
        availableMinutes: 180,
        effortFactors: {'MAD': 1.5},
        now: now,
      );

      expect(result.blocks.first.minutes, 90);
    });

    test('11. Prevents duplicate scheduled tasks', () {
      final result = adaptive.generateAdaptive(
        tasks: [
          task(id: 'A'),
          task(id: 'A'),
          task(id: 'B'),
        ],
        availableMinutes: 180,
        now: now,
      );

      expect(result.blocks.length, 2);
      expect(result.isFeasible, isTrue);
    });

    test('12. Reschedules after task completion', () {
      final result = adaptive.reschedule(
        updatedTasks: [
          task(id: 'A', status: 'completed'),
          task(id: 'B', minutes: 60),
        ],
        remainingAvailableMinutes: 60,
        now: now,
      );

      expect(result.blocks.length, 1);
      expect(result.blocks.first.taskId, 'B');
      expect(result.scheduledMinutes, 60);
    });

    test('13. Reschedules when availability changes', () {
      final result = adaptive.reschedule(
        updatedTasks: [
          task(id: 'A', minutes: 120),
          task(id: 'B', minutes: 90),
        ],
        remainingAvailableMinutes: 30,
        now: now,
      );

      expect(result.scheduledMinutes, 30);
      expect(result.isFeasible, isTrue);
    });

    test('14. Handles invalid task estimates', () {
      final result = adaptive.generateAdaptive(
        tasks: [
          task(id: 'A', minutes: 0),
          task(id: 'B', minutes: -20),
          task(id: 'C', minutes: 60),
        ],
        availableMinutes: 120,
        now: now,
      );

      expect(result.blocks.length, 1);
      expect(result.blocks.first.taskId, 'C');
    });

    test('15. Handles invalid historical effort factors', () {
      final result = adaptive.generateAdaptive(
        tasks: [task(id: 'A', minutes: 60)],
        availableMinutes: 120,
        effortFactors: {'MAD': double.nan},
        now: now,
      );

      expect(result.blocks.first.minutes, 60);
      expect(result.isFeasible, isTrue);
    });

    test('16. Handles conflicting same-day deadlines', () {
      final result = adaptive.generateAdaptive(
        tasks: [
          task(id: 'A', days: 0, importance: 1),
          task(id: 'B', days: 0, importance: 3),
        ],
        availableMinutes: 60,
        now: now,
      );

      expect(result.blocks.first.taskId, 'B');
      expect(result.isFeasible, isTrue);
    });
  });
}
