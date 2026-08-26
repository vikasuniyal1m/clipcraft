import 'package:flutter_starter_kit/features/projects/data/sticker_image_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('StickerImageFormatCodec', () {
    test('detects PNG magic and preserves png extension', () {
      final bytes = <int>[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00,
      ];
      expect(
        StickerImageFormatCodec.fromBytes(bytes),
        StickerImageFormat.png,
      );
      expect(
        StickerImageFormatCodec.extensionFor(StickerImageFormat.png),
        '.png',
      );
    });

    test('detects JPEG magic', () {
      expect(
        StickerImageFormatCodec.fromBytes(const [0xFF, 0xD8, 0xFF, 0xE0]),
        StickerImageFormat.jpeg,
      );
    });

    test('detects WebP RIFF header', () {
      final bytes = <int>[
        0x52, 0x49, 0x46, 0x46, // RIFF
        0x00, 0x00, 0x00, 0x00,
        0x57, 0x45, 0x42, 0x50, // WEBP
      ];
      expect(
        StickerImageFormatCodec.fromBytes(bytes),
        StickerImageFormat.webp,
      );
    });

    test('rejects empty and unknown files', () {
      expect(StickerImageFormatCodec.fromBytes(const []), isNull);
      expect(StickerImageFormatCodec.fromBytes(const [0x00, 0x01, 0x02]), isNull);
    });

    test('maps allowed extensions', () {
      expect(StickerImageFormatCodec.fromExtension('.png'), StickerImageFormat.png);
      expect(StickerImageFormatCodec.fromExtension('JPG'), StickerImageFormat.jpeg);
      expect(StickerImageFormatCodec.fromExtension('.webp'), StickerImageFormat.webp);
      expect(StickerImageFormatCodec.fromExtension('.gif'), isNull);
    });
  });
}
