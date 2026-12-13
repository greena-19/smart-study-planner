import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/study_plan.dart';

class StudyPlanRepository {
  final FirebaseFirestore _db;

  StudyPlanRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _plans(String uid) {
    return _db.collection('users').doc(uid).collection('studyPlans');
  }

  Stream<List<StudyPlan>> watchPlans(String uid) {
    return _plans(uid)
        .orderBy('generatedAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(StudyPlan.fromFirestore).toList());
  }

  // Composite index: method + generatedAt.
  Stream<List<StudyPlan>> watchPlansByMethod(String uid, String method) {
    if (!['baseline', 'adaptive'].contains(method)) {
      throw ArgumentError('Invalid scheduling method.');
    }

    return _plans(uid)
        .where('method', isEqualTo: method)
        .orderBy('generatedAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(StudyPlan.fromFirestore).toList());
  }

  Future<List<StudyPlan>> getPlans(String uid) async {
    final snapshot = await _plans(uid)
        .orderBy('generatedAt', descending: true)
        .get();

    return snapshot.docs.map(StudyPlan.fromFirestore).toList();
  }

  Future<StudyPlan?> getPlan(String uid, String planId) async {
    final document = await _plans(uid).doc(planId).get();

    if (!document.exists) {
      return null;
    }

    return StudyPlan.fromFirestore(document);
  }

  Future<String> savePlan(String uid, StudyPlan plan) async {
    _validate(plan);

    final reference = _plans(uid).doc();

    await reference.set({
      ...plan.toFirestore(),
      'generatedAt': FieldValue.serverTimestamp(),
    });

    return reference.id;
  }

  Future<void> deletePlan(String uid, String planId) async {
    await _plans(uid).doc(planId).delete();
  }

  void _validate(StudyPlan plan) {
    if (plan.availableMinutes < 0 || plan.availableMinutes > 1440) {
      throw ArgumentError('Invalid available study time.');
    }

    if (plan.scheduledMinutes > plan.availableMinutes) {
      throw ArgumentError('Study plan exceeds available time.');
    }

    if (!['baseline', 'adaptive'].contains(plan.method)) {
      throw ArgumentError('Invalid scheduling method.');
    }

    if (plan.taskIds.toSet().length != plan.taskIds.length) {
      throw ArgumentError('Duplicate tasks in study plan.');
    }

    for (final block in plan.scheduledBlocks) {
      if (block.taskId.isEmpty ||
          block.title.trim().isEmpty ||
          block.minutes <= 0 ||
          block.minutes > 1440 ||
          !block.priority.isFinite ||
          block.reason.trim().isEmpty) {
        throw ArgumentError('Invalid scheduled block.');
      }
    }
  }
}
