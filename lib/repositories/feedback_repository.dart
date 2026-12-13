import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/study_feedback.dart';

class FeedbackRepository {
  final FirebaseFirestore _db;

  FeedbackRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _feedback(String uid) {
    return _db.collection('users').doc(uid).collection('feedback');
  }

  Future<String> addFeedback(String uid, StudyFeedback feedback) async {
    if (feedback.taskId.isEmpty || feedback.courseId.isEmpty) {
      throw ArgumentError('Task and course are required.');
    }

    if (feedback.estimatedMinutes < 1 || feedback.estimatedMinutes > 1440) {
      throw ArgumentError('Invalid estimated duration.');
    }

    if (feedback.actualMinutes < 1 || feedback.actualMinutes > 1440) {
      throw ArgumentError('Invalid actual duration.');
    }

    final reference = _feedback(uid).doc(feedback.taskId);

    await reference.set(feedback.toFirestore());

    return reference.id;
  }

  Stream<List<StudyFeedback>> watchFeedback(String uid) {
    return _feedback(uid)
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs.map(StudyFeedback.fromFirestore).toList(),
        );
  }

  Future<List<StudyFeedback>> getFeedback(String uid) async {
    final snapshot = await _feedback(uid)
        .orderBy('createdAt', descending: true)
        .limit(100)
        .get();

    return snapshot.docs.map(StudyFeedback.fromFirestore).toList();
  }
}
