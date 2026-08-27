// Centralized runtime permission requests via [permission_handler].
//
// Feature code should call these helpers instead of talking to the plugin
// directly so denied / permanently-denied cases stay consistent.

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import '../api/api_result.dart';

/// Wrapper around [permission_handler] returning core [Result] types.
///
/// - [Success] `(true)` — permission granted (or limited on iOS photos).
/// - [Success] `(false)` — user denied this time (can ask again later).
/// - [Failure] with `PERMISSION_PERMANENTLY_DENIED` — open app settings.
class PermissionService {
  /// Creates a [PermissionService].
  const PermissionService();

  /// Requests camera access for taking photos.
  ///
  /// Returns [Result] as described on [PermissionService].
  Future<Result<bool>> requestCameraPermission() {
    return _request(Permission.camera);
  }

  /// Requests photo library / gallery access for picking images.
  ///
  /// Uses [Permission.photos] on iOS and Android 13+, and
  /// [Permission.storage] on older Android when needed.
  Future<Result<bool>> requestGalleryPermission() async {
    return _requestGalleryAccess(includeVideo: false);
  }

  /// Requests gallery access for importing videos (and images on iOS).
  Future<Result<bool>> requestGalleryVideoPermission() async {
    return _requestGalleryAccess(includeVideo: true, includePhoto: false);
  }

  /// Soft-prepares access for [ImagePicker] / system Photo Picker.
  ///
  /// On **Android 13+** the system picker works even when READ_MEDIA_* is
  /// denied — so this always returns [Success] `(true)` after optionally
  /// prompting (so Album browse can still gain access when the user accepts).
  ///
  /// On **iOS**, Photos permission is still required for the gallery picker.
  Future<Result<bool>> prepareSystemMediaPicker({
    required bool includeVideo,
    bool includePhoto = true,
  }) async {
    if (kIsWeb) {
      return const Success(true);
    }
    final result = await _requestGalleryAccess(
      includeVideo: includeVideo,
      includePhoto: includePhoto,
    );
    if (Platform.isAndroid) {
      return const Success(true);
    }
    return result;
  }

  /// Requests gallery access for the Album picker ([AlbumMediaFilter]).
  Future<Result<bool>> requestAlbumGalleryPermission({
    required bool includeVideo,
    required bool includePhoto,
  }) async {
    if (kIsWeb) {
      return const Success(true);
    }
    if (Platform.isIOS) {
      return _request(Permission.photos);
    }
    return _requestGalleryAccess(
      includeVideo: includeVideo,
      includePhoto: includePhoto,
    );
  }

  Future<Result<bool>> _requestGalleryAccess({
    required bool includeVideo,
    bool includePhoto = true,
  }) async {
    if (kIsWeb) {
      return const Success(true);
    }
    if (Platform.isIOS) {
      return _request(Permission.photos);
    }
    if (Platform.isAndroid) {
      final permissions = <Permission>[
        if (includePhoto) Permission.photos,
        if (includeVideo) Permission.videos,
      ];
      if (permissions.isEmpty) {
        permissions.add(Permission.photos);
      }

      // Request photos + videos together so Android 13+ shows one dialog.
      // Limited ("Select photos") counts as granted.
      final mediaResult = await _requestMany(permissions);
      if (mediaResult case Success(:final data) when data) {
        return mediaResult;
      }

      // Android 12 and below: Permission.photos / videos are no-ops
      // (API 33+ only). Fall back to READ_EXTERNAL_STORAGE.
      final storageResult = await _request(Permission.storage);
      if (storageResult case Success(:final data) when data) {
        return storageResult;
      }
      return mediaResult;
    }
    return _request(Permission.photos);
  }

  /// Requests notification permission (Android 13+ / iOS).
  ///
  /// Safe to call when already granted; never throws.
  Future<Result<bool>> requestNotificationPermission() {
    return _request(Permission.notification);
  }

  /// Requests microphone access for Audio → Record.
  ///
  /// Returns [Result] as described on [PermissionService].
  Future<Result<bool>> requestMicrophonePermission() {
    return _request(Permission.microphone);
  }

  /// Opens the OS app settings page so the user can enable a permission.
  ///
  /// Call after a `PERMISSION_PERMANENTLY_DENIED` failure when the user
  /// confirms via dialog.
  ///
  /// Returns `true` if the settings screen was opened.
  Future<bool> openAppSettingsPage() {
    return openAppSettings();
  }

  /// Shared request + status mapping for a single [permission].
  Future<Result<bool>> _request(Permission permission) {
    return _requestMany([permission]);
  }

  /// Requests [permissions] together and treats limited visual access as granted.
  Future<Result<bool>> _requestMany(List<Permission> permissions) async {
    try {
      if (kIsWeb) {
        return const Success(true);
      }

      var statuses = <Permission, PermissionStatus>{};
      for (final permission in permissions) {
        statuses[permission] = await permission.status;
      }
      if (_isGrantedOrLimited(statuses)) {
        return const Success(true);
      }

      // Always call request() even if status looks permanently denied.
      // Some Android OEMs and Android 14 limited-access flows report that
      // before the first prompt, which would skip the system dialog.
      statuses = await permissions.request();
      if (_isGrantedOrLimited(statuses)) {
        return const Success(true);
      }
      // Only "permanently denied" when nothing is usable AND at least one
      // permission is locked — partial grants must not block album browse.
      final anyPermanent = statuses.values.any(
        (status) => status.isPermanentlyDenied || status.isRestricted,
      );
      final anyUsable = statuses.values.any(
        (status) => status.isGranted || status.isLimited,
      );
      if (anyPermanent && !anyUsable) {
        return const Failure(
          message:
              'Permission was permanently denied. Enable it in Settings.',
          code: 'PERMISSION_PERMANENTLY_DENIED',
        );
      }
      return const Success(false);
    } catch (_) {
      return const Failure(
        message: 'Could not request permission. Please try again.',
        code: 'PERMISSION_REQUEST_FAILED',
      );
    }
  }

  /// Full grant, or Android 14 / iOS limited ("selected items") access.
  ///
  /// For visual media, any granted/limited status is enough to proceed —
  /// PhotoManager still enforces what the OS actually exposes.
  bool _isGrantedOrLimited(Map<Permission, PermissionStatus> statuses) {
    if (statuses.isEmpty) return false;
    return statuses.values.any(
      (status) => status.isGranted || status.isLimited,
    );
  }
}
