// Mock sticker catalog repository with local data.

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/api/api_result.dart';
import '../models/sticker.dart' as sticker_model;
import '../models/whats_new_pack.dart';
import 'emoji_catalog.dart';
import 'gif_catalog.dart';
import 'i_sticker_repository.dart';
import 'lottie_sticker_catalog.dart';
import 'sticker_image_format.dart';

/// Mock implementation of [IStickerRepository] with local sticker data.
///
/// This provides a working sticker catalog without requiring a backend.
/// Replace with a real API implementation when ready.
class StickerRepository implements IStickerRepository {
  StickerRepository();

  final List<sticker_model.Sticker> _recentlyUsed = [];
  final List<sticker_model.Sticker> _customStickers = [];
  bool _customLoaded = false;

  Future<void> _ensureCustomStickersLoaded() async {
    if (_customLoaded) return;
    _customLoaded = true;
    try {
      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(docs.path, 'custom_stickers'));
      if (!dir.existsSync()) return;
      final files = dir.listSync().whereType<File>().toList()
        ..sort((a, b) => b.path.compareTo(a.path));
      for (final file in files) {
        final ext = p.extension(file.path).toLowerCase();
        if (StickerImageFormatCodec.fromExtension(ext) == null) continue;
        final id = p.basenameWithoutExtension(file.path);
        if (_findById(id) != null) continue;
        _customStickers.add(
          sticker_model.Sticker(
            id: id,
            name: id.startsWith('custom_') ? 'Imported sticker' : id,
            source: file.path,
            thumbnail: file.path,
            category: sticker_model.StickerCategory.myStickers,
            type: sticker_model.StickerType.image,
            isAnimated: false,
          ),
        );
      }
    } catch (_) {
      // Catalog stays empty until the next successful import.
    }
  }

  sticker_model.Sticker? _findById(String id) {
    for (final sticker in _mockStickers) {
      if (sticker.id == id) return sticker;
    }
    for (final sticker in _customStickers) {
      if (sticker.id == id) return sticker;
    }
    return null;
  }

  @override
  Future<Result<List<sticker_model.Sticker>>> getStickers() async {
    await _ensureCustomStickersLoaded();
    return Success([..._mockStickers, ..._customStickers]);
  }

  @override
  Future<Result<List<sticker_model.Sticker>>> getStickersByCategory(sticker_model.StickerCategory category) async {
    await _ensureCustomStickersLoaded();
    if (category == sticker_model.StickerCategory.myStickers) {
      return Success(List.from(_customStickers));
    }
    final filtered = _mockStickers.where((s) => s.category == category).toList();
    return Success(filtered);
  }

  @override
  Future<Result<List<sticker_model.Sticker>>> searchStickers(String query) async {
    await _ensureCustomStickersLoaded();
    final catalog = [..._mockStickers, ..._customStickers];
    if (query.isEmpty) {
      return Success(catalog);
    }
    final lowerQuery = query.toLowerCase();
    final filtered = catalog.where((s) {
      return s.name.toLowerCase().contains(lowerQuery) ||
          s.source.contains(query);
    }).toList();
    return Success(filtered);
  }

  @override
  Future<Result<List<sticker_model.Sticker>>> getRecentlyUsed({int limit = 10}) async {
    await _ensureCustomStickersLoaded();
    return Success(_recentlyUsed.take(limit).toList());
  }

  @override
  Future<Result<void>> addToRecentlyUsed(String stickerId) async {
    await _ensureCustomStickersLoaded();
    final sticker = _findById(stickerId);
    if (sticker == null) {
      return const Failure(
        message: 'Sticker not found.',
        code: 'NOT_FOUND',
      );
    }
    _recentlyUsed.removeWhere((s) => s.id == stickerId);
    _recentlyUsed.insert(0, sticker);
    return const Success(null);
  }

  @override
  Future<Result<sticker_model.Sticker>> getStickerById(String id) async {
    await _ensureCustomStickersLoaded();
    final sticker = _findById(id);
    if (sticker == null) {
      return const Failure(
        message: 'Sticker not found.',
        code: 'NOT_FOUND',
      );
    }
    return Success(sticker);
  }

  @override
  Future<Result<sticker_model.Sticker>> importCustomSticker({
    required String sourcePath,
    required String fileName,
  }) async {
    await _ensureCustomStickersLoaded();
    try {
      final sourceFile = File(sourcePath);
      if (!sourceFile.existsSync()) {
        return const Failure(
          message: 'Source file not found.',
          code: 'FILE_NOT_FOUND',
        );
      }

      final bytes = await sourceFile.readAsBytes();
      if (bytes.isEmpty) {
        return const Failure(
          message: 'This file is empty or could not be read.',
          code: 'INVALID_FORMAT',
        );
      }

      final detected = StickerImageFormatCodec.fromBytes(bytes);
      if (detected == null) {
        return const Failure(
          message: 'Please select a PNG, JPG, or WebP file.',
          code: 'INVALID_FORMAT',
        );
      }

      final docs = await getApplicationDocumentsDirectory();
      final customStickersDir = Directory(p.join(docs.path, 'custom_stickers'));
      if (!customStickersDir.existsSync()) {
        await customStickersDir.create(recursive: true);
      }

      final timestamp = DateTime.now().microsecondsSinceEpoch;
      final stickerId = 'custom_$timestamp';
      final extension = StickerImageFormatCodec.extensionFor(detected);
      final targetPath = p.join(customStickersDir.path, '$stickerId$extension');
      // Byte copy keeps PNG/WebP alpha; never re-encode.
      await sourceFile.copy(targetPath);

      final displayName = p.basenameWithoutExtension(fileName);
      final sticker = sticker_model.Sticker(
        id: stickerId,
        name: displayName.isEmpty ? 'Imported sticker' : displayName,
        source: targetPath,
        thumbnail: targetPath,
        category: sticker_model.StickerCategory.myStickers,
        type: sticker_model.StickerType.image,
        isAnimated: false,
      );

      _customStickers.insert(0, sticker);

      return Success(sticker);
    } catch (e) {
      return Failure(
        message: 'Failed to import sticker: ${e.toString()}',
        code: 'IMPORT_FAILED',
      );
    }
  }

  /// Mock sticker catalog data.
  /// Built-in catalog uses unicode glyphs (no missing PNG assets).
  static sticker_model.Sticker _glyphSticker({
    required String id,
    required String name,
    required String glyph,
    required sticker_model.StickerCategory category,
  }) {
    return sticker_model.Sticker(
      id: id,
      name: name,
      source: glyph,
      thumbnail: glyph,
      category: category,
      type: sticker_model.StickerType.emoji,
    );
  }

  static final List<sticker_model.Sticker> _mockStickers = [
    // Trending
    _glyphSticker(id: 'trend_001', name: 'Fire', glyph: '🔥', category: sticker_model.StickerCategory.trending),
    _glyphSticker(id: 'trend_002', name: '100', glyph: '💯', category: sticker_model.StickerCategory.trending),
    _glyphSticker(id: 'trend_003', name: 'Love Eyes', glyph: '😍', category: sticker_model.StickerCategory.trending),
    _glyphSticker(id: 'trend_004', name: 'Smirk', glyph: '😏', category: sticker_model.StickerCategory.trending),
    _glyphSticker(id: 'trend_005', name: 'Thumbs Up', glyph: '👍', category: sticker_model.StickerCategory.trending),
    // Funny
    _glyphSticker(id: 'funny_001', name: 'Laughing', glyph: '😂', category: sticker_model.StickerCategory.funny),
    _glyphSticker(id: 'funny_002', name: 'Crying', glyph: '😭', category: sticker_model.StickerCategory.funny),
    _glyphSticker(id: 'funny_003', name: 'Rofl', glyph: '🤣', category: sticker_model.StickerCategory.funny),
    _glyphSticker(id: 'funny_004', name: 'Facepalm', glyph: '🤦', category: sticker_model.StickerCategory.funny),
    _glyphSticker(id: 'funny_005', name: 'Mind Blown', glyph: '🤯', category: sticker_model.StickerCategory.funny),
    // Love
    _glyphSticker(id: 'love_001', name: 'Heart', glyph: '❤️', category: sticker_model.StickerCategory.love),
    _glyphSticker(id: 'love_002', name: 'Kiss', glyph: '😘', category: sticker_model.StickerCategory.love),
    _glyphSticker(id: 'love_003', name: 'Blowing Kiss', glyph: '💋', category: sticker_model.StickerCategory.love),
    _glyphSticker(id: 'love_004', name: 'Love Letter', glyph: '💌', category: sticker_model.StickerCategory.love),
    _glyphSticker(id: 'love_005', name: 'Hugging', glyph: '🤗', category: sticker_model.StickerCategory.love),
    // Celebration
    _glyphSticker(id: 'celeb_001', name: 'Party Popper', glyph: '🎉', category: sticker_model.StickerCategory.celebration),
    _glyphSticker(id: 'celeb_002', name: 'Confetti', glyph: '🎊', category: sticker_model.StickerCategory.celebration),
    _glyphSticker(id: 'celeb_003', name: 'Cake', glyph: '🎂', category: sticker_model.StickerCategory.celebration),
    _glyphSticker(id: 'celeb_004', name: 'Balloons', glyph: '🎈', category: sticker_model.StickerCategory.celebration),
    _glyphSticker(id: 'celeb_005', name: 'Champagne', glyph: '🥂', category: sticker_model.StickerCategory.celebration),
    // Reaction
    _glyphSticker(id: 'react_001', name: 'Angry', glyph: '😠', category: sticker_model.StickerCategory.reaction),
    _glyphSticker(id: 'react_002', name: 'Sad', glyph: '😢', category: sticker_model.StickerCategory.reaction),
    _glyphSticker(id: 'react_003', name: 'Surprised', glyph: '😮', category: sticker_model.StickerCategory.reaction),
    _glyphSticker(id: 'react_004', name: 'Wink', glyph: '😉', category: sticker_model.StickerCategory.reaction),
    _glyphSticker(id: 'react_005', name: 'Cool', glyph: '😎', category: sticker_model.StickerCategory.reaction),
    // Emoji (unicode catalog)
    ...kEmojiStickers,
    // GIF
    ...kGifStickers,
    // Lottie (bundled vector animations)
    ...kLottieStickers,
    // What's New illustrated PNG packs only (GIF/Lottie already listed above)
    ...WhatsNewCatalog.allStickers.where((s) => s.id.startsWith('wn_')),
    // Arrows
    _glyphSticker(id: 'arrow_001', name: 'Arrow Up', glyph: '⬆️', category: sticker_model.StickerCategory.arrows),
    _glyphSticker(id: 'arrow_002', name: 'Arrow Down', glyph: '⬇️', category: sticker_model.StickerCategory.arrows),
    _glyphSticker(id: 'arrow_003', name: 'Arrow Left', glyph: '⬅️', category: sticker_model.StickerCategory.arrows),
    _glyphSticker(id: 'arrow_004', name: 'Arrow Right', glyph: '➡️', category: sticker_model.StickerCategory.arrows),
    _glyphSticker(id: 'arrow_005', name: 'Double Arrow', glyph: '↔️', category: sticker_model.StickerCategory.arrows),
    // Shapes
    _glyphSticker(id: 'shape_001', name: 'Circle', glyph: '🔴', category: sticker_model.StickerCategory.shapes),
    _glyphSticker(id: 'shape_002', name: 'Square', glyph: '🟦', category: sticker_model.StickerCategory.shapes),
    _glyphSticker(id: 'shape_003', name: 'Triangle', glyph: '🔺', category: sticker_model.StickerCategory.shapes),
    _glyphSticker(id: 'shape_004', name: 'Star', glyph: '⭐', category: sticker_model.StickerCategory.shapes),
    _glyphSticker(id: 'shape_005', name: 'Diamond', glyph: '💎', category: sticker_model.StickerCategory.shapes),
    // Seasonal
    _glyphSticker(id: 'season_001', name: 'Snowflake', glyph: '❄️', category: sticker_model.StickerCategory.seasonal),
    _glyphSticker(id: 'season_002', name: 'Christmas Tree', glyph: '🎄', category: sticker_model.StickerCategory.seasonal),
    _glyphSticker(id: 'season_003', name: 'Pumpkin', glyph: '🎃', category: sticker_model.StickerCategory.seasonal),
    _glyphSticker(id: 'season_004', name: 'Sun', glyph: '☀️', category: sticker_model.StickerCategory.seasonal),
    _glyphSticker(id: 'season_005', name: 'Rainbow', glyph: '🌈', category: sticker_model.StickerCategory.seasonal),
  ];
}
