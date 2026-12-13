import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

class NotificationService {
  static final NotificationService instance = NotificationService._();

  NotificationService._();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  static const String studyTopic = 'study_reminders';

  Future<bool> initialize() async {
    try {
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      final authorized =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional;

      if (!authorized) {
        debugPrint('Notification permission denied.');
        return false;
      }

      await _messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );

      debugPrint('Notification permission granted.');
      return true;
    } catch (error) {
      debugPrint('Notification setup failed: $error');
      return false;
    }
  }

  Future<String?> getToken() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        final apnsToken = await _messaging.getAPNSToken();

        if (apnsToken == null) {
          debugPrint('APNs token unavailable.');
          return null;
        }
      }

      // TODO: Migrate to register() and onRegistered.
      // ignore: deprecated_member_use
      return await _messaging.getToken();
    } catch (error) {
      debugPrint('FCM token unavailable: $error');
      return null;
    }
  }

  Future<bool> subscribeToReminders() async {
    try {
      if (await getToken() == null) {
        return false;
      }

      await _messaging.subscribeToTopic(studyTopic);

      debugPrint('Subscribed to study reminders.');
      return true;
    } catch (error) {
      debugPrint('Topic subscription failed: $error');
      return false;
    }
  }

  Future<bool> unsubscribeFromReminders() async {
    try {
      await _messaging.unsubscribeFromTopic(studyTopic);

      debugPrint('Unsubscribed from study reminders.');
      return true;
    } catch (error) {
      debugPrint('Topic unsubscription failed: $error');
      return false;
    }
  }

  Stream<RemoteMessage> get foregroundMessages => FirebaseMessaging.onMessage;

  Stream<RemoteMessage> get openedMessages =>
      FirebaseMessaging.onMessageOpenedApp;

  Future<RemoteMessage?> getInitialMessage() => _messaging.getInitialMessage();
}
