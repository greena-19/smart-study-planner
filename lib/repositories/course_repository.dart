import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/course.dart';

class CourseRepository {
  final FirebaseFirestore _db;

  CourseRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> _courses(String uid) {
    return _db.collection('users').doc(uid).collection('courses');
  }

  Stream<List<Course>> watchCourses(String uid) {
    return _courses(uid)
        .orderBy('name')
        .snapshots()
        .map((snapshot) => snapshot.docs.map(Course.fromFirestore).toList());
  }

  Future<List<Course>> getCourses(String uid) async {
    final snapshot = await _courses(uid).orderBy('name').get();

    return snapshot.docs.map(Course.fromFirestore).toList();
  }

  Future<String> addCourse(String uid, Course course) async {
    _validate(course);

    final ref = _courses(uid).doc();

    await ref.set(course.toFirestore());

    return ref.id;
  }

  Future<void> updateCourse(String uid, Course course) async {
    _validate(course);

    if (course.id.isEmpty) {
      throw ArgumentError('Course ID is required.');
    }

    await _courses(uid).doc(course.id).update(course.toFirestore());
  }

  void _validate(Course course) {
    if (course.name.trim().isEmpty || course.name.trim().length > 200) {
      throw ArgumentError('Invalid course name.');
    }

    if (course.term.trim().isEmpty || course.term.trim().length > 100) {
      throw ArgumentError('Invalid academic term.');
    }

    if (!RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(course.color)) {
      throw ArgumentError('Invalid course color.');
    }
  }
}
