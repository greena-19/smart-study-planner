import 'package:cloud_firestore/cloud_firestore.dart';

class StudyFeedback {
  final String id;
  final String taskId;
  final String courseId;
  final bool recommendationAccepted;
  final int estimatedMinutes;
  final int actualMinutes;
  final DateTime? createdAt;

  const StudyFeedback({
    required this.id,
    required this.taskId,
    required this.courseId,
    required this.recommendationAccepted,
    required this.estimatedMinutes,
    required this.actualMinutes,
    this.createdAt,
  });

  double get effortRatio =>
      estimatedMinutes > 0 ? actualMinutes / estimatedMinutes : 1.0;

  factory StudyFeedback.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data()!;

    return StudyFeedback(
      id: document.id,
      taskId: data['taskId'] as String,
      courseId: data['courseId'] as String,
      recommendationAccepted: data['recommendationAccepted'] as bool,
      estimatedMinutes: data['estimatedMinutes'] as int,
      actualMinutes: data['actualMinutes'] as int,
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'taskId': taskId,
      'courseId': courseId,
      'recommendationAccepted': recommendationAccepted,
      'estimatedMinutes': estimatedMinutes,
      'actualMinutes': actualMinutes,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}
