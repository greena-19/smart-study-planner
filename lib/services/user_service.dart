import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class UserService {
  final FirebaseFirestore _db;

  UserService({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> userRef(String uid) {
    return _db.collection('users').doc(uid);
  }

  Future<void> createOrUpdateProfile(User user) async {
    final ref = userRef(user.uid);

    await _db.runTransaction((transaction) async {
      final snapshot = await transaction.get(ref);

      if (!snapshot.exists) {
        transaction.set(ref, {
          'uid': user.uid,
          'displayName': user.displayName ?? 'Student',
          'email': user.email ?? '',
          'role': 'student',
          'notificationEnabled': true,
          'preferences': {'studyReminders': true, 'dailyStudyMinutes': 180},
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      } else {
        transaction.update(ref, {'updatedAt': FieldValue.serverTimestamp()});
      }
    });
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchProfile(String uid) {
    return userRef(uid).snapshots();
  }

  Future<void> updatePreferences({
    required String uid,
    required bool notifications,
    required bool reminders,
    required int dailyStudyMinutes,
  }) async {
    if (dailyStudyMinutes < 0 || dailyStudyMinutes > 1440) {
      throw ArgumentError('Invalid daily study duration.');
    }

    await userRef(uid).update({
      'notificationEnabled': notifications,
      'preferences.studyReminders': reminders,
      'preferences.dailyStudyMinutes': dailyStudyMinutes,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}
