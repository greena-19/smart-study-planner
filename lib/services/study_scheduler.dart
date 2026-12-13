import '../models/study_task.dart';

class ScheduledBlock {
  final String taskId;
  final String title;
  final int minutes;
  final double priority;
  final String reason;

  const ScheduledBlock({
    required this.taskId,
    required this.title,
    required this.minutes,
    required this.priority,
    required this.reason,
  });
}

class StudySchedule {
  final List<ScheduledBlock> blocks;
  final int availableMinutes;
  final String method;

  StudySchedule({
    required List<ScheduledBlock> blocks,
    required this.availableMinutes,
    required this.method,
  }) : blocks = List.unmodifiable(blocks);

  int get scheduledMinutes =>
      blocks.fold(0, (total, block) => total + block.minutes);

  int get remainingMinutes => availableMinutes - scheduledMinutes;

  bool get isFeasible =>
      scheduledMinutes <= availableMinutes &&
      blocks.every((block) => block.minutes > 0) &&
      blocks.map((block) => block.taskId).toSet().length == blocks.length;
}

class StudyScheduler {
  double priorityScore(StudyTaskRecord task, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);

    final deadline = DateTime(
      task.dueAt.year,
      task.dueAt.month,
      task.dueAt.day,
    );

    final days = deadline.difference(today).inDays;

    final double urgency;

    if (days < 0) {
      urgency = 12;
    } else if (days == 0) {
      urgency = 10;
    } else if (days == 1) {
      urgency = 8;
    } else if (days <= 3) {
      urgency = 6;
    } else if (days <= 7) {
      urgency = 4;
    } else {
      urgency = 2;
    }

    final difficulty = switch (task.difficulty.toLowerCase()) {
      'hard' => 3,
      'medium' => 2,
      _ => 1,
    };

    return urgency + task.importance * 2.0 + difficulty;
  }

  String explain(StudyTaskRecord task, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);

    final deadline = DateTime(
      task.dueAt.year,
      task.dueAt.month,
      task.dueAt.day,
    );

    if (deadline.isBefore(today)) {
      return 'This task is overdue and needs attention.';
    }

    if (deadline == today) {
      return 'This task is due today.';
    }

    if (deadline.difference(today).inDays <= 1) {
      return 'The deadline is approaching.';
    }

    if (task.importance >= 3) {
      return 'This task has high importance.';
    }

    if (task.difficulty.toLowerCase() == 'hard') {
      return 'This task requires additional study effort.';
    }

    return 'This task is pending and should be scheduled.';
  }

  StudySchedule generateBaseline({
    required List<StudyTaskRecord> tasks,
    required int availableMinutes,
    DateTime? now,
  }) {
    if (availableMinutes < 0 || availableMinutes > 1440) {
      throw ArgumentError('Available minutes must be between 0 and 1440.');
    }

    final referenceTime = now ?? DateTime.now();

    final pending = tasks
        .where(
          (task) =>
              !task.isCompleted &&
              task.id.isNotEmpty &&
              task.estimatedMinutes > 0,
        )
        .toList();

    pending.sort((a, b) {
      final comparison = priorityScore(
        b,
        referenceTime,
      ).compareTo(priorityScore(a, referenceTime));

      if (comparison != 0) {
        return comparison;
      }

      final deadlineComparison = a.dueAt.compareTo(b.dueAt);

      if (deadlineComparison != 0) {
        return deadlineComparison;
      }

      return a.id.compareTo(b.id);
    });

    final blocks = <ScheduledBlock>[];
    final scheduledIds = <String>{};

    int remaining = availableMinutes;

    for (final task in pending) {
      if (remaining <= 0) break;

      if (!scheduledIds.add(task.id)) continue;

      final allocated = task.estimatedMinutes > remaining
          ? remaining
          : task.estimatedMinutes;

      blocks.add(
        ScheduledBlock(
          taskId: task.id,
          title: task.title,
          minutes: allocated,
          priority: priorityScore(task, referenceTime),
          reason: explain(task, referenceTime),
        ),
      );

      remaining -= allocated;
    }

    return StudySchedule(
      blocks: blocks,
      availableMinutes: availableMinutes,
      method: 'baseline',
    );
  }
}
