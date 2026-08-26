// Firebase Cloud Messaging helpers — permission, token persistence, handlers.
//
// Call [FcmService.initializeForUser] after auth confirms a logged-in user.
// Register [firebaseMessagingBackgroundHandler] in `main` before [runApp].

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';

import '../../features/profile/data/i_profile_repository.dart';
import '../api/api_result.dart';
import '../constants/firestore_constants.dart';
import '../utils/local_storage.dart';
import 'permission_service.dart';

/// Top-level background message handler required by [firebase_messaging].
///
/// Must be a top-level or static function (not a closure / instance method).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // Background isolate — initialize if needed (options come from native config
  // / default app created in the main isolate via firebase_options.dart).
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp();
  }
  debugPrint(
    '[FCM background] id=${message.messageId} '
    'title=${message.notification?.title}',
  );
}

/// Manages FCM permission, token storage, and foreground notifications.
class FcmService {
  /// Creates an [FcmService].
  ///
  /// [profileRepository] — Used to save `fcmToken` on the profile document.
  /// [localStorage] — Reads the in-app notifications preference.
  /// [permissionService] — Requests OS notification permission.
  /// [messaging] — Optional override for tests.
  /// [messengerKey] — Optional [ScaffoldMessenger] key for foreground snackbars.
  FcmService({
    required IProfileRepository profileRepository,
    required this.localStorage,
    PermissionService? permissionService,
    FirebaseMessaging? messaging,
    this.messengerKey,
  })  : _profiles = profileRepository,
        _permissions = permissionService ?? const PermissionService(),
        _messaging = messaging ?? FirebaseMessaging.instance;

  final IProfileRepository _profiles;

  /// Local storage used for the notifications preference flag.
  final LocalStorage localStorage;

  final PermissionService _permissions;
  final FirebaseMessaging _messaging;

  /// Key used to show foreground SnackBars from [MyApp].
  final GlobalKey<ScaffoldMessengerState>? messengerKey;

  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<String>? _tokenRefreshSub;
  String? _initializedForUid;

  /// Requests permission, saves the FCM token, and attaches message handlers.
  ///
  /// [uid] — Signed-in user's Firebase Auth uid (profile document id).
  ///
  /// Safe to call multiple times for the same [uid]; re-runs when uid changes.
  /// Returns [Success] even when the user denies notifications (no crash /
  /// hard failure) — push is simply skipped until permission is granted.
  Future<Result<void>> initializeForUser(String uid) async {
    if (_initializedForUid == uid) {
      return const Success<void>(null);
    }

    try {
      // In-app preference from Settings (default: enabled).
      final pref = localStorage.getString(LocalStorage.notificationsEnabledKey);
      if (pref == 'false') {
        debugPrint('[FCM] Skipped — notifications disabled in Settings');
        return const Success<void>(null);
      }

      // OS permission via permission_handler (Android 13+ / iOS).
      final osPermission = await _permissions.requestNotificationPermission();
      switch (osPermission) {
        case Failure(:final code):
          debugPrint('[FCM] Notification permission failure: $code');
          return const Success<void>(null);
        case Success(:final data):
          if (!data) {
            debugPrint('[FCM] Notification permission denied — continuing without push');
            return const Success<void>(null);
          }
      }

      // Request gallery permission for photo/video access.
      final galleryPermission = await _permissions.requestGalleryPermission();
      switch (galleryPermission) {
        case Failure(:final code):
          debugPrint('[FCM] Gallery permission failure: $code');
          // Continue even if gallery permission fails - non-blocking
        case Success(:final data):
          if (!data) {
            debugPrint('[FCM] Gallery permission denied — user can grant later');
          }
      }

      // Also align with Firebase Messaging's own permission API (iOS).
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        debugPrint('[FCM] Firebase Messaging permission denied — skipping token');
        return const Success<void>(null);
      }

      final token = await _messaging.getToken();
      if (token != null && token.isNotEmpty) {
        await _saveToken(uid, token);
      }

      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub = _messaging.onTokenRefresh.listen((newToken) {
        unawaited(_saveToken(uid, newToken));
      });

      await _foregroundSub?.cancel();
      _foregroundSub = FirebaseMessaging.onMessage.listen(_onForegroundMessage);

      _initializedForUid = uid;
      return const Success<void>(null);
    } catch (error, stack) {
      debugPrint('[FCM] init failed (non-fatal): $error\n$stack');
      return const Success<void>(null);
    }
  }

  /// Clears local FCM listeners (e.g. on sign-out).
  Future<void> disposeHandlers() async {
    await _foregroundSub?.cancel();
    await _tokenRefreshSub?.cancel();
    _foregroundSub = null;
    _tokenRefreshSub = null;
    _initializedForUid = null;
  }

  /// Persists [token] on the user's profile document as `fcmToken`.
  ///
  /// Merge-creates a stub profile when the user has not opened Profile yet.
  Future<void> _saveToken(String uid, String token) async {
    final result = await _profiles.updateProfile(uid, {
      'uid': uid,
      FirestoreConstants.fcmToken: token,
    });
    switch (result) {
      case Failure(:final message):
        debugPrint('[FCM] Failed to save token: $message');
      case Success():
        break;
    }
  }

  /// Shows a simple SnackBar for foreground notification payloads.
  void _onForegroundMessage(RemoteMessage message) {
    final title = message.notification?.title ?? 'Notification';
    final body = message.notification?.body ?? message.data.toString();
    debugPrint('[FCM foreground] $title — $body');

    final messenger = messengerKey?.currentState;
    messenger?.showSnackBar(
      SnackBar(
        content: Text('$title\n$body'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}
