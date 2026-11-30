import 'package:flutter_starter_kit/features/projects/models/sticker.dart' as sticker_model;
import 'package:flutter_starter_kit/features/projects/models/sticker_layer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StickerLayer.uniqueId', () {
    test('returns an id that is not in the existing set', () {
      final existing = {'sticker_a', 'sticker_b'};
      final id = StickerLayer.uniqueId(existing);
      expect(existing.contains(id), isFalse);
      expect(id.startsWith('sticker_'), isTrue);
    });
  });

  group('StickerLayer.duplicated', () {
    test('assigns a unique id and preserves source, transform, duration, opacity', () {
      const source = StickerLayer(
        id: 'sticker_src',
        stickerId: 'catalog_star',
        timelineStartMs: 1200,
        durationMs: 4500,
        trimStartMs: 200,
        trimEndMs: 4000,
        x: 0.2,
        y: -0.1,
        scale: 1.4,
        rotation: 15,
        opacity: 0.7,
        blendMode: StickerBlendMode.multiply,
        glyph: '🔥',
        sourcePath: 'https://example.com/a.gif',
        isAnimated: true,
      );
      final copy = source.duplicated(id: 'sticker_copy');
      expect(copy.id, 'sticker_copy');
      expect(copy.id, isNot(source.id));
      expect(copy.stickerId, source.stickerId);
      expect(copy.timelineStartMs, source.timelineStartMs);
      expect(copy.durationMs, source.durationMs);
      expect(copy.trimStartMs, source.trimStartMs);
      expect(copy.trimEndMs, source.trimEndMs);
      expect(copy.scale, source.scale);
      expect(copy.rotation, source.rotation);
      expect(copy.opacity, source.opacity);
      expect(copy.blendMode, source.blendMode);
      expect(copy.glyph, source.glyph);
      expect(copy.sourcePath, source.sourcePath);
      expect(copy.isAnimated, source.isAnimated);
      expect(copy.x, closeTo(source.x + 0.08, 0.0001));
      expect(copy.y, closeTo(source.y + 0.08, 0.0001));
    });

    test('keeps the duplicate inside the canvas when offset would overflow', () {
      const source = StickerLayer(
        id: 'sticker_src',
        stickerId: 'catalog_star',
        timelineStartMs: 0,
        x: 0.98,
        y: 0.98,
      );
      final copy = source.duplicated(id: 'sticker_copy');
      expect(copy.x, inInclusiveRange(-1.0, 1.0));
      expect(copy.y, inInclusiveRange(-1.0, 1.0));
      expect(copy.x, isNot(source.x));
      expect(copy.y, isNot(source.y));
    });
  });

  group('StickerLayer GIF fields', () {
    test('isGif requires animated source and no emoji glyph', () {
      const gif = StickerLayer(
        id: 's1',
        stickerId: 'gif_cat',
        timelineStartMs: 0,
        sourcePath: 'https://example.com/cat.gif',
        isAnimated: true,
      );
      expect(gif.isGif, isTrue);

      const emoji = StickerLayer(
        id: 's2',
        stickerId: 'emoji_fire',
        timelineStartMs: 0,
        glyph: '🔥',
        sourcePath: 'https://example.com/cat.gif',
        isAnimated: true,
      );
      expect(emoji.isGif, isFalse);
      expect(emoji.isEmoji, isTrue);
    });

    test('round-trips sourcePath and isAnimated in JSON', () {
      const layer = StickerLayer(
        id: 's1',
        stickerId: 'gif_cat',
        timelineStartMs: 500,
        durationMs: 4000,
        sourcePath: 'https://media.giphy.com/media/mlvseq9yvZhba/giphy.gif',
        isAnimated: true,
      );
      final restored = StickerLayer.fromJson(layer.toJson());
      expect(restored.sourcePath, layer.sourcePath);
      expect(restored.isAnimated, isTrue);
      expect(restored.isGif, isTrue);
    });
    test('round-trips in/out/loop animation fields in JSON', () {
      const layer = StickerLayer(
        id: 's1',
        stickerId: 'emoji_fire',
        timelineStartMs: 0,
        glyph: '🔥',
        inAnimation: 'fade',
        inAnimationDurationMs: 400,
        outAnimation: 'zoom',
        outAnimationDurationMs: 350,
        loopAnimation: 'pulse',
        loopAnimationDurationMs: 900,
      );
      final restored = StickerLayer.fromJson(layer.toJson());
      expect(restored.inAnimation, 'fade');
      expect(restored.inAnimationDurationMs, 400);
      expect(restored.outAnimation, 'zoom');
      expect(restored.outAnimationDurationMs, 350);
      expect(restored.loopAnimation, 'pulse');
      expect(restored.loopAnimationDurationMs, 900);
      final copy = layer.duplicated(id: 's2');
      expect(copy.inAnimation, layer.inAnimation);
      expect(copy.loopAnimation, layer.loopAnimation);
    });
  });

  group('StickerLayer appearance', () {
    test('clamps opacity and round-trips blendMode in JSON', () {
      const layer = StickerLayer(
        id: 's1',
        stickerId: 'custom_1',
        timelineStartMs: 0,
        opacity: 0.42,
        blendMode: StickerBlendMode.screen,
      );
      final restored = StickerLayer.fromJson(layer.toJson());
      expect(restored.opacity, 0.42);
      expect(restored.blendMode, StickerBlendMode.screen);
    });

    test('unknown blendMode falls back to normal and clamps opacity', () {
      final restored = StickerLayer.fromJson({
        'id': 's1',
        'stickerId': 'x',
        'blendMode': 'hardLight',
        'opacity': 2.5,
      });
      expect(restored.blendMode, StickerBlendMode.normal);
      expect(restored.opacity, 1.0);
    });
  });

  group('Sticker.isLocalFile', () {
    test('is true for imported file paths and false for assets/urls/emoji', () {
      const imported = sticker_model.Sticker(
        id: 'custom_1',
        name: 'Mine',
        source: '/docs/custom_stickers/custom_1.png',
        thumbnail: '/docs/custom_stickers/custom_1.png',
        category: sticker_model.StickerCategory.myStickers,
        type: sticker_model.StickerType.image,
      );
      const asset = sticker_model.Sticker(
        id: 'trend_001',
        name: 'Fire',
        source: 'assets/stickers/fire.png',
        thumbnail: 'assets/stickers/thumbs/fire.png',
        category: sticker_model.StickerCategory.trending,
        type: sticker_model.StickerType.image,
      );
      expect(imported.isLocalFile, isTrue);
      expect(asset.isLocalFile, isFalse);
      expect(
        const sticker_model.Sticker(
          id: 'emoji_1',
          name: 'Grin',
          source: '😀',
          thumbnail: '😀',
          category: sticker_model.StickerCategory.emoji,
          type: sticker_model.StickerType.emoji,
        ).isLocalFile,
        isFalse,
      );
    });
  });
}
