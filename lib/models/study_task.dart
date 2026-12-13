import 'package:cloud_firestore/cloud_firestore.dart';

class StudyTaskRecord {
  final String id;
  final String title;
  final String courseId;
  final DateTime dueAt;
  final int estimatedMinutes;
  final String difficulty;
  final int importance;
  final String status;
  final DateTime? createdAt;

  const StudyTaskRecord({
    required this.id,
    required this.title,
    required this.courseId,
    required this.dueAt,
    required this.estimatedMinutes,
    required this.difficulty,
    required this.importance,
    this.status = 'pending',
    this.createdAt,
  });

  bool get isCompleted => status == 'completed';

  factory StudyTaskRecord.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data()!;

    return StudyTaskRecord(
      id: document.id,
      title: data['title'] as String,
      courseId: data['courseId'] as String,
      dueAt: (data['dueAt'] as Timestamp).toDate(),
      estimatedMinutes: data['estimatedMinutes'] as int,
      difficulty: data['difficulty'] as String,
      importance: data['importance'] as int,
      status: data['status'] as String? ?? 'pending',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'title': title.trim(),
      'courseId': courseId,
      'dueAt': Timestamp.fromDate(dueAt),
      'estimatedMinutes': estimatedMinutes,
      'difficulty': difficulty,
      'importance': importance,
      'status': status,
      'createdAt': createdAt == null
          ? FieldValue.serverTimestamp()
          : Timestamp.fromDate(createdAt!),
    };
  }

  StudyTaskRecord copyWith({
    String? title,
    String? courseId,
    DateTime? dueAt,
    int? estimatedMinutes,
    String? difficulty,
    int? importance,
    String? status,
  }) {
    return StudyTaskRecord(
      id: id,
      title: title ?? this.title,
      courseId: courseId ?? this.courseId,
      dueAt: dueAt ?? this.dueAt,
      estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
      difficulty: difficulty ?? this.difficulty,
      importance: importance ?? this.importance,
      status: status ?? this.status,
      createdAt: createdAt,
    );
  }
}
