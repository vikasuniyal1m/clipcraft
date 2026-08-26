// Sticker import repository interface.

import '../../../core/api/api_result.dart';
import '../../projects/models/sticker.dart' as sticker_model;

/// Repository interface for custom sticker import operations.
abstract class IStickerImportRepository {
  /// Imports a custom sticker from the device gallery.
  Future<Result<sticker_model.Sticker>> importStickerFromGallery();
}