import '../models/study_task.dart';
import 'study_scheduler.dart';

class AdaptiveScheduler {
  final StudyScheduler baseline = StudyScheduler();

  int adjustedMinutes(StudyTaskRecord task, Map<String, double> effortFactors) {
    final rawFactor = effortFactors[task.courseId] ?? 1.0;

    final factor = rawFactor.isFinite
        ? rawFactor.clamp(0.5, 2.0).toDouble()
        : 1.0;

    return (task.estimatedMinutes * factor).ceil().clamp(1, 2880).toInt();
  }

  double adaptiveScore(
    StudyTaskRecord task,
    DateTime now,
    int requiredMinutes,
    int availableMinutes,
  ) {
    final today = DateTime.utc(now.year, now.month, now.day);

    final deadline = DateTime.utc(
      task.dueAt.year,
      task.dueAt.month,
      task.dueAt.day,
    );

    final days = deadline.difference(today).inDays;

    final urgency = days < 0 ? 30.0 : 24.0 / (days + 1);

    final importance = task.importance * 4.0;

    final difficulty = switch (task.difficulty.toLowerCase()) {
      'hard' => 3.0,
      'medium' => 2.0,
      _ => 1.0,
    };

    final completionBonus = requiredMinutes <= availableMinutes ? 6.0 : 0.0;

    final efficiency = 60.0 / requiredMinutes.clamp(15, 2880);

    return urgency + importance + difficulty + completionBonus + efficiency;
  }

  StudySchedule generateAdaptive({
    required List<StudyTaskRecord> tasks,
    required int availableMinutes,
    Map<String, double> effortFactors = const {},
    DateTime? now,
  }) {
    if (availableMinutes < 0 || availableMinutes > 1440) {
      throw ArgumentError('Available minutes must be between 0 and 1440.');
    }

    final referenceTime = now ?? DateTime.now();

    final uniqueTasks = <String, StudyTaskRecord>{};

    for (final task in tasks) {
      if (!task.isCompleted &&
          task.id.isNotEmpty &&
          task.estimatedMinutes > 0) {
        uniqueTasks[task.id] = task;
      }
    }

    final pending = uniqueTasks.values.toList();
    final blocks = <ScheduledBlock>[];

    int remaining = availableMinutes;

    while (remaining > 0 && pending.isNotEmpty) {
      pending.sort((a, b) {
        final scoreA = adaptiveScore(
          a,
          referenceTime,
          adjustedMinutes(a, effortFactors),
          remaining,
        );

        final scoreB = adaptiveScore(
          b,
          referenceTime,
          adjustedMinutes(b, effortFactors),
          remaining,
        );

        final comparison = scoreB.compareTo(scoreA);

        if (comparison != 0) {
          return comparison;
        }

        final deadlineComparison = a.dueAt.compareTo(b.dueAt);

        if (deadlineComparison != 0) {
          return deadlineComparison;
        }

        return a.id.compareTo(b.id);
      });

      final task = pending.removeAt(0);

      final required = adjustedMinutes(task, effortFactors);

      final allocated = required <= remaining ? required : remaining;

      final priority = adaptiveScore(task, referenceTime, required, remaining);

      String reason = baseline.explain(task, referenceTime);

      if (required != task.estimatedMinutes) {
        reason += ' Study duration adjusted using previous performance.';
      }

      if (allocated < required) {
        reason += ' Partial study session due to limited availability.';
      } else {
        reason += ' Full estimated duration fits the remaining study time.';
      }

      blocks.add(
        ScheduledBlock(
          taskId: task.id,
          title: task.title,
          minutes: allocated,
          priority: priority,
          reason: reason,
        ),
      );

      remaining -= allocated;
    }

    final schedule = StudySchedule(
      blocks: blocks,
      availableMinutes: availableMinutes,
      method: 'adaptive',
    );

    if (!schedule.isFeasible) {
      return baseline.generateBaseline(
        tasks: tasks,
        availableMinutes: availableMinutes,
        now: referenceTime,
      );
    }

    return schedule;
  }

  StudySchedule reschedule({
    required List<StudyTaskRecord> updatedTasks,
    required int remainingAvailableMinutes,
    Map<String, double> effortFactors = const {},
    DateTime? now,
  }) {
    return generateAdaptive(
      tasks: updatedTasks,
      availableMinutes: remainingAvailableMinutes,
      effortFactors: effortFactors,
      now: now,
    );
  }
}
