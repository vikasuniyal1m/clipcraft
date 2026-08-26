// Sticker catalog repository interface.

import '../../../core/api/api_result.dart';
import '../models/sticker.dart';

/// Repository interface for sticker catalog operations.
abstract class IStickerRepository {
  /// Gets all stickers in the catalog.
  Future<Result<List<Sticker>>> getStickers();

  /// Gets stickers filtered by category.
  Future<Result<List<Sticker>>> getStickersByCategory(StickerCategory category);

  /// Searches stickers by name or metadata.
  Future<Result<List<Sticker>>> searchStickers(String query);

  /// Gets recently used stickers.
  Future<Result<List<Sticker>>> getRecentlyUsed({int limit = 10});

  /// Adds a sticker to recently used.
  Future<Result<void>> addToRecentlyUsed(String stickerId);

  /// Gets a specific sticker by ID.
  Future<Result<Sticker>> getStickerById(String id);

  /// Imports a custom sticker from a file path.
  Future<Result<Sticker>> importCustomSticker({
    required String sourcePath,
    required String fileName,
  });
}
