// Thin wrapper around Firebase Analytics for consistent event naming.

import 'package:firebase_analytics/firebase_analytics.dart';

/// Logs analytics events and screen views via [FirebaseAnalytics].
class AnalyticsService {
  /// Creates an analytics service.
  ///
  /// [analytics] — Optional override for tests; defaults to the Firebase
  /// singleton.
  AnalyticsService({FirebaseAnalytics? analytics, bool enabled = true})
      : _analytics = enabled ? analytics ?? FirebaseAnalytics.instance : null;

  final FirebaseAnalytics? _analytics;

  /// Logs a custom event.
  ///
  /// [name] — Event name (snake_case recommended by Firebase).
  /// [params] — Optional string/number/bool parameters.
  Future<void> logEvent(
    String name, {
    Map<String, Object>? params,
  }) {
    return _analytics?.logEvent(name: name, parameters: params) ??
        Future<void>.value();
  }

  /// Logs a screen view for navigation analytics.
  ///
  /// [screenName] — Logical screen name (e.g. `home`, `profile`).
  Future<void> logScreenView(String screenName) {
    return _analytics?.logScreenView(screenName: screenName) ??
        Future<void>.value();
  }

  /// Observer for [MaterialApp.router] / [GoRouter] to auto-log screens.
  FirebaseAnalyticsObserver? get observer {
    final analytics = _analytics;
    return analytics == null
        ? null
        : FirebaseAnalyticsObserver(analytics: analytics);
  }
}
