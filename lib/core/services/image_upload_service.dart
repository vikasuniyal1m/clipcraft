// Picks an image from the gallery, compresses it, and uploads to Storage.
//
// Checks gallery permission first; if permanently denied and a [BuildContext]
// is provided, offers an "Open Settings" dialog. Returns [Result] — never throws.

import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../api/api_result.dart';
import '../widgets/custom_dialog.dart';
import 'permission_service.dart';

/// Gallery picker + Firebase Storage upload helper.
///
/// Use from any feature that needs an image URL (e.g. profile photo).
class ImageUploadService {
  /// Creates an [ImageUploadService].
  ///
  /// [picker] / [storage] / [permissionService] — Optional overrides for tests.
  ImageUploadService({
    ImagePicker? picker,
    FirebaseStorage? storage,
    PermissionService? permissionService,
  })  : _picker = picker ?? ImagePicker(),
        _storage = storage ?? FirebaseStorage.instance,
        _permissions = permissionService ?? const PermissionService();

  final ImagePicker _picker;
  final FirebaseStorage _storage;
  final PermissionService _permissions;

  /// Opens the gallery, compresses the image, uploads to [storagePath].
  ///
  /// [storagePath] — Full Storage object path, e.g. `profiles/{uid}/avatar.jpg`.
  /// [context] — When set, shows an "Open Settings" dialog if gallery access
  /// is permanently denied.
  ///
  /// Returns [Success] with the download URL, [Failure] if the user cancels
  /// (`code: CANCELLED`), permission issues, or pick/compress/upload errors.
  Future<Result<String>> pickAndUploadImage({
    required String storagePath,
    BuildContext? context,
  }) async {
    final permission = await _permissions.prepareSystemMediaPicker(
      includeVideo: false,
      includePhoto: true,
    );
    switch (permission) {
      case Failure(:final message, :final code):
        if (code == 'PERMISSION_PERMANENTLY_DENIED' &&
            context != null &&
            context.mounted) {
          final open = await showCustomDialog(
            context: context,
            title: 'Photo access needed',
            message:
                'Gallery permission is turned off. Open Settings to allow '
                'photo access so you can update your profile picture.',
            confirmLabel: 'Open Settings',
            cancelLabel: 'Not now',
          );
          if (open == true) {
            await _permissions.openAppSettingsPage();
          }
        }
        return Failure(message: message, code: code);
      case Success(:final data):
        if (!data) {
          return const Failure(
            message: 'Gallery permission is required to pick a photo.',
            code: 'PERMISSION_DENIED',
          );
        }
    }

    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (picked == null) {
        return const Failure(
          message: 'No image selected.',
          code: 'CANCELLED',
        );
      }

      final compressed = await _compressImage(File(picked.path));
      final fileToUpload = compressed ?? File(picked.path);

      final ref = _storage.ref(storagePath);
      final snapshot = await ref.putFile(
        fileToUpload,
        SettableMetadata(contentType: _contentTypeFor(fileToUpload.path)),
      );
      final url = await snapshot.ref.getDownloadURL();
      return Success(url);
    } on FirebaseException catch (error) {
      return Failure(
        message: error.message ?? 'Image upload failed.',
        code: error.code,
      );
    } catch (_) {
      return const Failure(
        message: 'Could not upload image. Please try again.',
        code: 'IMAGE_UPLOAD_FAILED',
      );
    }
  }

  /// Compresses [file] to JPEG in a temp directory; returns null on failure.
  Future<File?> _compressImage(File file) async {
    try {
      final dir = await getTemporaryDirectory();
      final targetPath = p.join(
        dir.path,
        'upload_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      final result = await FlutterImageCompress.compressAndGetFile(
        file.absolute.path,
        targetPath,
        quality: 70,
        minWidth: 1024,
        minHeight: 1024,
        format: CompressFormat.jpeg,
      );
      if (result == null) return null;
      return File(result.path);
    } catch (_) {
      return null;
    }
  }

  /// Best-effort content type from file extension.
  String _contentTypeFor(String path) {
    final ext = p.extension(path).toLowerCase();
    switch (ext) {
      case '.png':
        return 'image/png';
      case '.webp':
        return 'image/webp';
      case '.gif':
        return 'image/gif';
      default:
        return 'image/jpeg';
    }
  }
}
