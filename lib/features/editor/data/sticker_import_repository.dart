// Gallery image picker → custom sticker import.

import 'dart:io';

import 'package:image_picker/image_picker.dart';

import '../../../core/api/api_result.dart';
import '../../../core/services/permission_service.dart';
import '../../projects/data/sticker_image_format.dart';
import '../../projects/models/sticker.dart' as sticker_model;
import 'i_sticker_import_repository.dart';

/// Imports custom stickers using [ImagePicker] and stores them in the app.
class StickerImportRepository implements IStickerImportRepository {
  /// Creates a [StickerImportRepository].
  StickerImportRepository({
    ImagePicker? picker,
    PermissionService? permissionService,
  })  : _picker = picker ?? ImagePicker(),
        _permissions = permissionService ?? const PermissionService();

  final ImagePicker _picker;
  final PermissionService _permissions;

  @override
  Future<Result<sticker_model.Sticker>> importStickerFromGallery() async {
    final permission = await _permissions.prepareSystemMediaPicker(
      includeVideo: false,
      includePhoto: true,
    );
    switch (permission) {
      case Failure(:final message, :final code):
        return Failure(message: message, code: code);
      case Success(:final data):
        if (!data) {
          return const Failure(
            message: 'Gallery access is required to import stickers.',
            code: 'PERMISSION_DENIED',
          );
        }
    }

    try {
      // No maxWidth / imageQuality: keep original PNG/WebP bytes (alpha).
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        requestFullMetadata: false,
      );
      if (picked == null) {
        return const Failure(
          message: 'No image selected.',
          code: 'CANCELLED',
        );
      }

      final sourceFile = File(picked.path);
      if (!sourceFile.existsSync()) {
        return const Failure(
          message: 'Source file not found.',
          code: 'FILE_NOT_FOUND',
        );
      }

      final bytes = await sourceFile.readAsBytes();
      if (bytes.isEmpty || StickerImageFormatCodec.fromBytes(bytes) == null) {
        return const Failure(
          message: 'Please select a PNG, JPG, or WebP file.',
          code: 'INVALID_FORMAT',
        );
      }

      final sticker = sticker_model.Sticker(
        id: 'temp_${DateTime.now().microsecondsSinceEpoch}',
        name: picked.name,
        source: picked.path,
        thumbnail: picked.path,
        category: sticker_model.StickerCategory.myStickers,
        type: sticker_model.StickerType.image,
        isAnimated: false,
      );

      return Success(sticker);
    } catch (e) {
      return Failure(
        message: 'Could not import sticker: ${e.toString()}',
        code: 'IMPORT_FAILED',
      );
    }
  }
}
