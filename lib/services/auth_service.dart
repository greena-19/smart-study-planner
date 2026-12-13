import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter/foundation.dart';

import 'user_service.dart';

class AuthService {
  final FirebaseAuth _auth;
  final UserService _users;

  AuthService({FirebaseAuth? auth, UserService? users})
    : _auth = auth ?? FirebaseAuth.instance,
      _users = users ?? UserService();

  static Future<void>? _googleInitialization;

  static Future<void> _initializeGoogle() =>
      _googleInitialization ??= GoogleSignIn.instance.initialize();

  User? get currentUser => _auth.currentUser;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  Future<void> _syncProfile(User? user) async {
    if (user == null) {
      debugPrint('Firestore: No authenticated user');
      return;
    }

    debugPrint('Firestore: Creating user profile');

    try {
      await _users.createOrUpdateProfile(user);
      debugPrint('Firestore: Profile saved successfully');
    } catch (e, stackTrace) {
      debugPrint('Firestore profile error: $e');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }

  Future<UserCredential> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    await credential.user?.updateDisplayName(name.trim());
    await credential.user?.reload();

    await _syncProfile(_auth.currentUser);

    return credential;
  }

  Future<UserCredential> signIn({
    required String email,
    required String password,
  }) async {
    debugPrint('Auth: Email sign-in started');

    final credential = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    debugPrint('Auth: Email sign-in successful');

    await _syncProfile(credential.user);

    return credential;
  }

  Future<UserCredential> signInWithGoogle() async {
    debugPrint('Auth: Google sign-in started');

    await _initializeGoogle();

    final account = await GoogleSignIn.instance.authenticate();
    final idToken = account.authentication.idToken;

    if (idToken == null) {
      throw FirebaseAuthException(code: 'missing-google-token');
    }

    final credential = await _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );

    debugPrint('Auth: Google sign-in successful');

    await _syncProfile(credential.user);

    return credential;
  }

  Future<void> syncCurrentProfile() async {
    await _syncProfile(_auth.currentUser);
  }

  Future<void> resetPassword(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  Future<void> signOut() async {
    try {
      if (_auth.currentUser?.providerData.any(
            (p) => p.providerId == 'google.com',
          ) ??
          false) {
        await _initializeGoogle();
        await GoogleSignIn.instance.signOut();
      }
    } finally {
      await _auth.signOut();
      debugPrint('Auth: User signed out');
    }
  }

  static String errorMessage(FirebaseAuthException error) {
    switch (error.code) {
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password.';
      case 'email-already-in-use':
        return 'An account already exists with this email.';
      case 'weak-password':
        return 'Please choose a stronger password.';
      case 'network-request-failed':
        return 'Check your internet connection and try again.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later.';
      case 'operation-not-allowed':
        return 'This sign-in method is not enabled.';
      case 'account-exists-with-different-credential':
        return 'Sign in using your existing account method.';
      case 'missing-google-token':
        return 'Google did not return a sign-in token. Please try again.';
      default:
        return 'Authentication failed. Please try again.';
    }
  }
}
