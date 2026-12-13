import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/study_task.dart';

class TaskRepository {
  final FirebaseFirestore _db;

  TaskRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _tasks(String uid) {
    return _db.collection('users').doc(uid).collection('tasks');
  }

  Stream<List<StudyTaskRecord>> watchTasks(String uid) {
    return _tasks(uid)
        .orderBy('dueAt')
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(StudyTaskRecord.fromFirestore).toList(),
        );
  }

  // Composite index: status + dueAt.
  Stream<List<StudyTaskRecord>> watchTasksByStatus(String uid, String status) {
    if (!['pending', 'completed'].contains(status)) {
      throw ArgumentError('Invalid task status.');
    }

    return _tasks(uid)
        .where('status', isEqualTo: status)
        .orderBy('dueAt')
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(StudyTaskRecord.fromFirestore).toList(),
        );
  }

  // Composite index: courseId + dueAt.
  Stream<List<StudyTaskRecord>> watchTasksByCourse(
    String uid,
    String courseId,
  ) {
    return _tasks(uid)
        .where('courseId', isEqualTo: courseId)
        .orderBy('dueAt')
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(StudyTaskRecord.fromFirestore).toList(),
        );
  }

  Future<List<StudyTaskRecord>> getTasks(String uid) async {
    final snapshot = await _tasks(uid).orderBy('dueAt').get();

    return snapshot.docs.map(StudyTaskRecord.fromFirestore).toList();
  }

  Future<String> addTask(String uid, StudyTaskRecord task) async {
    _validate(task);

    final ref = _tasks(uid).doc();

    await ref.set({
      ...task.toFirestore(),
      'createdAt': FieldValue.serverTimestamp(),
    });

    return ref.id;
  }

  Future<void> updateTask(String uid, StudyTaskRecord task) async {
    _validate(task);

    if (task.id.isEmpty) {
      throw ArgumentError('Task ID cannot be empty.');
    }

    final data = task.toFirestore();
    data.remove('createdAt');

    await _tasks(uid).doc(task.id).update(data);
  }

  Future<void> setCompleted(String uid, String taskId, bool completed) async {
    await _tasks(uid)
        .doc(taskId)
        .update({'status': completed ? 'completed' : 'pending'});
  }

  Future<void> deleteTask(String uid, String taskId) async {
    await _tasks(uid).doc(taskId).delete();
  }

  void _validate(StudyTaskRecord task) {
    if (task.title.trim().isEmpty) {
      throw ArgumentError('Task title is required.');
    }

    if (task.courseId.trim().isEmpty) {
      throw ArgumentError('Course is required.');
    }

    if (task.estimatedMinutes < 1 || task.estimatedMinutes > 1440) {
      throw ArgumentError('Invalid estimated duration.');
    }

    if (task.importance < 1 || task.importance > 5) {
      throw ArgumentError('Importance must be between 1 and 5.');
    }

    if (!['easy', 'medium', 'hard'].contains(task.difficulty.toLowerCase())) {
      throw ArgumentError('Invalid difficulty level.');
    }

    if (!['pending', 'completed'].contains(task.status)) {
      throw ArgumentError('Invalid task status.');
    }
  }
}
