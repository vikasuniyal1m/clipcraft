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
    return _requestGalleryAccess(includeVideo: true);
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
    if (includeVideo) {
      // Includes storage fallback on Android 12 and below.
      return _requestGalleryAccess(includeVideo: true);
    }
    return _requestGalleryAccess(includeVideo: false);
  }

  Future<Result<bool>> _requestGalleryAccess({
    required bool includeVideo,
  }) async {
    if (kIsWeb) {
      return const Success(true);
    }
    if (Platform.isAndroid) {
      if (includeVideo) {
        final videos = await Permission.videos.status;
        if (videos.isGranted) {
          return const Success(true);
        }
        final videosResult = await _request(Permission.videos);
        if (videosResult case Success(:final data) when data) {
          return videosResult;
        }
        if (videosResult case Failure(:final code)
            when code == 'PERMISSION_PERMANENTLY_DENIED') {
          return videosResult;
        }
      }

      // Android 13+ (API 33): READ_MEDIA_IMAGES → Permission.photos
      // Older: READ_EXTERNAL_STORAGE → Permission.storage
      final photos = await Permission.photos.status;
      if (photos.isGranted || photos.isLimited) {
        return const Success(true);
      }
      // Try photos first; fall back to storage on older devices.
      final photosResult = await _request(Permission.photos);
      if (photosResult case Success(:final data) when data) {
        return photosResult;
      }
      if (photosResult case Failure(:final code)
          when code == 'PERMISSION_PERMANENTLY_DENIED') {
        return photosResult;
      }
      final storage = await Permission.storage.status;
      if (storage.isDenied || storage.isRestricted || storage.isLimited) {
        return _request(Permission.storage);
      }
      if (storage.isGranted) {
        return const Success(true);
      }
      return photosResult;
    }
    return _request(Permission.photos);
  }

  /// Requests notification permission (Android 13+ / iOS).
  ///
  /// Safe to call when already granted; never throws.
  Future<Result<bool>> requestNotificationPermission() {
    return _request(Permission.notification);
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
  Future<Result<bool>> _request(Permission permission) async {
    try {
      if (kIsWeb) {
        return const Success(true);
      }

      var status = await permission.status;
      if (status.isGranted || status.isLimited) {
        return const Success(true);
      }
      if (status.isPermanentlyDenied) {
        return const Failure(
          message:
              'Permission was permanently denied. Enable it in Settings.',
          code: 'PERMISSION_PERMANENTLY_DENIED',
        );
      }

      status = await permission.request();
      if (status.isGranted || status.isLimited) {
        return const Success(true);
      }
      if (status.isPermanentlyDenied) {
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
}
