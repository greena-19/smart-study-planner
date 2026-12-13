import 'package:flutter/foundation.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';

class FirebaseMonitoringService {
  static final FirebaseMonitoringService instance =
      FirebaseMonitoringService._();

  FirebaseMonitoringService._();

  final FirebaseRemoteConfig _config = FirebaseRemoteConfig.instance;

  final FirebaseAnalytics _analytics = FirebaseAnalytics.instance;

  final FirebaseCrashlytics _crashlytics = FirebaseCrashlytics.instance;

  static const adaptiveKey = 'adaptive_scheduling_enabled';

  Future<void> initialize() async {
    if (kDebugMode) {
      try {
        await _analytics.setAnalyticsCollectionEnabled(true);
        debugPrint('Firebase Analytics collection enabled.');
      } catch (e) {
        debugPrint('Analytics initialization failed: $e');
      }
    }

    FlutterError.onError = _crashlytics.recordFlutterFatalError;

    PlatformDispatcher.instance.onError = (error, stack) {
      _crashlytics.recordError(error, stack, fatal: true);
      return true;
    };

    await _config.setDefaults({adaptiveKey: true});

    await _config.setConfigSettings(
      RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 10),
        minimumFetchInterval: kDebugMode
            ? Duration.zero
            : const Duration(hours: 1),
      ),
    );

    await refreshConfiguration();
  }

  bool get adaptiveSchedulingEnabled => _config.getBool(adaptiveKey);

  Future<bool> refreshConfiguration() async {
    try {
      await _config.fetchAndActivate();
    } catch (error) {
      debugPrint('Remote Config unavailable; using cached defaults.');
    }

    return adaptiveSchedulingEnabled;
  }

  Future<void> _logEvent(String name, {Map<String, Object>? parameters}) async {
    try {
      await _analytics.logEvent(name: name, parameters: parameters);
      debugPrint('Analytics event logged: $name');
    } catch (e) {
      debugPrint('Analytics event failed: $name - $e');
    }
  }

  Future<void> logTaskCreated() async {
    await _logEvent('study_task_created');
  }

  Future<void> logPlanGenerated({
    required String method,
    required int availableMinutes,
    required int scheduledMinutes,
  }) async {
    await _logEvent(
      'study_plan_generated',
      parameters: {
        'method': method,
        'available_minutes': availableMinutes,
        'scheduled_minutes': scheduledMinutes,
      },
    );
  }

  Future<void> logPlanSaved({required String method}) async {
    await _logEvent('study_plan_saved', parameters: {'method': method});
  }

  Future<void> logFeedbackSubmitted({required bool accepted}) async {
    await _logEvent(
      'study_feedback_submitted',
      parameters: {'accepted': accepted ? 1 : 0},
    );
  }

  Future<void> recordError(Object error, StackTrace stack) async {
    await _crashlytics.recordError(error, stack, fatal: false);
  }

  void triggerTestCrash() {
    if (kDebugMode) {
      _crashlytics.crash();
    }
  }
}
