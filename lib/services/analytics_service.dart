import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';

import '../utils/logger.dart';

/// Screen-view observer that is safe to attach before Firebase is initialised.
///
/// The app initialises Firebase lazily (splash screen), so touching
/// `FirebaseAnalytics.instance` during the first build would throw.
/// Route events that occur before Firebase is ready are simply skipped.
class SafeAnalyticsObserver extends NavigatorObserver {
  FirebaseAnalyticsObserver? _delegate;

  FirebaseAnalyticsObserver? get _ready {
    if (_delegate != null) return _delegate;
    try {
      if (Firebase.apps.isEmpty) return null;
      _delegate =
          FirebaseAnalyticsObserver(analytics: FirebaseAnalytics.instance);
    } catch (_) {
      return null;
    }
    return _delegate;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    try {
      _ready?.didPush(route, previousRoute);
    } catch (_) {}
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    try {
      _ready?.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    } catch (_) {}
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    try {
      _ready?.didPop(route, previousRoute);
    } catch (_) {}
  }
}

/// Thin, fail-safe wrapper around Firebase Analytics.
///
/// Every method swallows errors so analytics can never break the app.
/// No personal data (names, emails, content titles) is ever sent — only IDs
/// and coarse types.
class AnalyticsService {
  AnalyticsService._();

  static FirebaseAnalytics get _fa => FirebaseAnalytics.instance;

  static Future<void> _log(String name, [Map<String, Object>? params]) async {
    try {
      if (Firebase.apps.isEmpty) return;
      await _fa.logEvent(name: name, parameters: params);
    } catch (e) {
      Logger.w('Analytics event "$name" failed: $e');
    }
  }

  /// Associate events with the (opaque) Firebase UID.
  static Future<void> setUser(String? uid) async {
    try {
      if (Firebase.apps.isEmpty) return;
      await _fa.setUserId(id: uid);
    } catch (e) {
      Logger.w('Analytics setUserId failed: $e');
    }
  }

  static Future<void> logLogin() => _log('login', {'method': 'email'});

  static Future<void> logLogout() async {
    await _log('logout');
    await setUser(null);
  }

  static Future<void> logCourseOpen(String courseId) =>
      _log('course_open', {'course_id': courseId});

  static Future<void> logModuleOpen(String courseId, String moduleId) =>
      _log('module_open', {'course_id': courseId, 'module_id': moduleId});

  /// [contentType] e.g. video, pdf, note.
  static Future<void> logContentView({
    required String courseId,
    required String moduleId,
    required String contentId,
    required String contentType,
  }) =>
      _log('content_view', {
        'course_id': courseId,
        'module_id': moduleId,
        'content_id': contentId,
        'content_type': contentType,
      });

  static Future<void> logNotificationOpen(String? type) =>
      _log('notification_open', {'type': type ?? 'unknown'});

  static Future<void> logScreenshotAttempt() => _log('screenshot_attempt');
}
