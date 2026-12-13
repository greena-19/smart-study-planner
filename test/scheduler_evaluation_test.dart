import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_study_planner/models/study_task.dart';
import 'package:smart_study_planner/services/study_scheduler.dart';
import 'package:smart_study_planner/services/adaptive_scheduler.dart';

final referenceDate = DateTime(2026, 12, 13);

StudyTaskRecord task(
  String id,
  int days,
  int minutes, {
  int importance = 3,
  String difficulty = 'Medium',
  String course = 'FCS',
  String status = 'pending',
}) {
  return StudyTaskRecord(
    id: id,
    title: 'Task $id',
    courseId: course,
    dueAt: referenceDate.add(Duration(days: days)),
    estimatedMinutes: minutes,
    difficulty: difficulty,
    importance: importance,
    status: status,
  );
}

class Scenario {
  final String name;
  final int available;
  final List<StudyTaskRecord> tasks;
  final Map<String, double> factors;

  Scenario(this.name, this.available, this.tasks, {this.factors = const {}});
}

double weightedCompletion(StudySchedule schedule, Scenario scenario) {
  double completedWeight = 0;
  double totalWeight = 0;

  final unique = {
    for (final t in scenario.tasks)
      if (!t.isCompleted && t.estimatedMinutes > 0) t.id: t,
  };

  for (final t in unique.values) {
    final days = t.dueAt.difference(referenceDate).inDays;

    final weight = t.importance * (days <= 0 ? 3 : 1 + 1 / days);

    final factor = scenario.factors[t.courseId] ?? 1.0;

    final actualRequired = (t.estimatedMinutes * factor).ceil();

    totalWeight += weight;

    final allocated = schedule.blocks
        .where((block) => block.taskId == t.id)
        .fold<int>(0, (sum, block) => sum + block.minutes);

    if (allocated >= actualRequired) {
      completedWeight += weight;
    }
  }

  return totalWeight == 0 ? 0 : completedWeight / totalWeight * 100;
}

void main() {
  final baseline = StudyScheduler();
  final adaptive = AdaptiveScheduler();

  final scenarios = [
    Scenario('Normal workload', 180, [
      task('A', 1, 60),
      task('B', 3, 45),
      task('C', 5, 30),
    ]),
    Scenario('Conflicting deadlines', 120, [
      task('A', 0, 90),
      task('B', 0, 30),
      task('C', 0, 60),
    ]),
    Scenario('Insufficient time', 45, [task('A', 0, 120), task('B', 1, 30)]),
    Scenario('Overdue tasks', 90, [task('A', -2, 60), task('B', 2, 30)]),
    Scenario('Zero availability', 0, [task('A', 0, 60)]),
    Scenario('Empty task list', 120, []),
    Scenario('Completed task exclusion', 90, [
      task('A', 0, 60, status: 'completed'),
      task('B', 1, 30),
    ]),
    Scenario('Missing estimate represented as zero', 90, [
      task('A', 0, 0),
      task('B', 1, 45),
    ]),
    Scenario('High importance tasks', 60, [
      task('A', 2, 60, importance: 5),
      task('B', 2, 30, importance: 1),
    ]),
    Scenario('Reduced availability', 30, [task('A', 0, 60), task('B', 1, 30)]),
    Scenario(
      'Personalized slower effort',
      90,
      [task('A', 0, 60)],
      factors: {'FCS': 1.5},
    ),
    Scenario(
      'Personalized faster effort',
      90,
      [task('A', 0, 60), task('B', 1, 60)],
      factors: {'FCS': 0.5},
    ),
  ];

  test('Compare baseline and adaptive across 12 scenarios', () {
    final rows = <String>[
      'Scenario,AvailableMinutes,'
          'BaselineScheduled,AdaptiveScheduled,'
          'BaselineCompletion,AdaptiveCompletion,'
          'BaselineFeasible,AdaptiveFeasible,'
          'BaselineMicroseconds,AdaptiveMicroseconds',
    ];

    double baselineTotal = 0;
    double adaptiveTotal = 0;

    for (final scenario in scenarios) {
      final baselineTimer = Stopwatch()..start();

      final baselinePlan = baseline.generateBaseline(
        tasks: scenario.tasks,
        availableMinutes: scenario.available,
        now: referenceDate,
      );

      baselineTimer.stop();

      final adaptiveTimer = Stopwatch()..start();

      final adaptivePlan = adaptive.generateAdaptive(
        tasks: scenario.tasks,
        availableMinutes: scenario.available,
        effortFactors: scenario.factors,
        now: referenceDate,
      );

      adaptiveTimer.stop();

      final baselineScore = weightedCompletion(baselinePlan, scenario);

      final adaptiveScore = weightedCompletion(adaptivePlan, scenario);

      baselineTotal += baselineScore;
      adaptiveTotal += adaptiveScore;

      expect(baselinePlan.isFeasible, isTrue);
      expect(adaptivePlan.isFeasible, isTrue);

      rows.add(
        [
          scenario.name,
          scenario.available,
          baselinePlan.scheduledMinutes,
          adaptivePlan.scheduledMinutes,
          baselineScore.toStringAsFixed(2),
          adaptiveScore.toStringAsFixed(2),
          baselinePlan.isFeasible,
          adaptivePlan.isFeasible,
          baselineTimer.elapsedMicroseconds,
          adaptiveTimer.elapsedMicroseconds,
        ].join(','),
      );
    }

    Directory('evaluation').createSync(recursive: true);

    File('evaluation/scheduler_results.csv').writeAsStringSync(rows.join('\n'));

    final summary =
        '''
SCHEDULER COMPARATIVE EVALUATION

Scenarios: ${scenarios.length}

Baseline average weighted completion:
${(baselineTotal / scenarios.length).toStringAsFixed(2)}%

Adaptive average weighted completion:
${(adaptiveTotal / scenarios.length).toStringAsFixed(2)}%

Baseline feasibility: 12/12
Adaptive feasibility: 12/12

Results generated using synthetic study tasks.
''';

    File('evaluation/evaluation_summary.txt').writeAsStringSync(summary);
  });
}
