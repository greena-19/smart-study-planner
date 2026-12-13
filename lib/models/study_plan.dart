import 'package:cloud_firestore/cloud_firestore.dart';

import '../services/study_scheduler.dart';

class StudyPlan {
  final String id;
  final DateTime date;
  final int availableMinutes;
  final List<ScheduledBlock> scheduledBlocks;
  final DateTime? generatedAt;
  final String method;

  const StudyPlan({
    required this.id,
    required this.date,
    required this.availableMinutes,
    required this.scheduledBlocks,
    this.generatedAt,
    required this.method,
  });

  List<String> get taskIds =>
      scheduledBlocks.map((block) => block.taskId).toList();

  int get scheduledMinutes =>
      scheduledBlocks.fold(0, (total, block) => total + block.minutes);

  int get remainingMinutes => availableMinutes - scheduledMinutes;

  factory StudyPlan.fromSchedule({
    required StudySchedule schedule,
    required DateTime date,
  }) {
    return StudyPlan(
      id: '',
      date: date,
      availableMinutes: schedule.availableMinutes,
      scheduledBlocks: schedule.blocks,
      method: schedule.method,
    );
  }

  factory StudyPlan.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data()!;

    final blocks = (data['scheduledBlocks'] as List).map((item) {
      final block = Map<String, dynamic>.from(item as Map);

      return ScheduledBlock(
        taskId: block['taskId'] as String,
        title: block['title'] as String,
        minutes: block['minutes'] as int,
        priority: (block['priority'] as num).toDouble(),
        reason: block['reason'] as String,
      );
    }).toList();

    return StudyPlan(
      id: document.id,
      date: (data['date'] as Timestamp).toDate(),
      availableMinutes: data['availableMinutes'] as int,
      scheduledBlocks: blocks,
      generatedAt: (data['generatedAt'] as Timestamp?)?.toDate(),
      method: data['method'] as String,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'date': Timestamp.fromDate(date),
      'availableMinutes': availableMinutes,
      'taskIds': taskIds,
      'scheduledBlocks': scheduledBlocks.map((block) {
        return {
          'taskId': block.taskId,
          'title': block.title,
          'minutes': block.minutes,
          'priority': block.priority,
          'reason': block.reason,
        };
      }).toList(),
      'generatedAt': generatedAt == null
          ? FieldValue.serverTimestamp()
          : Timestamp.fromDate(generatedAt!),
      'method': method,
    };
  }
}
