// Detects PNG / JPEG / WebP from extension or file magic bytes.

/// Supported static sticker image formats.
enum StickerImageFormat {
  png,
  jpeg,
  webp,
}

/// File-header and extension checks for custom sticker import.
class StickerImageFormatCodec {
  StickerImageFormatCodec._();

  static const _pngMagic = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  static const _jpegMagic = [0xFF, 0xD8, 0xFF];
  static const _riff = [0x52, 0x49, 0x46, 0x46]; // RIFF
  static const _webp = [0x57, 0x45, 0x42, 0x50]; // WEBP

  /// File extensions accepted for import (includes jpeg alias).
  static const allowedExtensions = {'.png', '.jpg', '.jpeg', '.webp'};

  /// Maps an extension (with or without dot) to a format, if supported.
  static StickerImageFormat? fromExtension(String extension) {
    switch (extension.toLowerCase().replaceFirst('.', '')) {
      case 'png':
        return StickerImageFormat.png;
      case 'jpg':
      case 'jpeg':
        return StickerImageFormat.jpeg;
      case 'webp':
        return StickerImageFormat.webp;
      default:
        return null;
    }
  }

  /// Detects format from magic bytes. Returns null when the file is not a
  /// supported still image (preserves PNG/WebP identity — no re-encoding).
  static StickerImageFormat? fromBytes(List<int> bytes) {
    if (_startsWith(bytes, _pngMagic)) return StickerImageFormat.png;
    if (_startsWith(bytes, _jpegMagic)) return StickerImageFormat.jpeg;
    if (bytes.length >= 12 &&
        _startsWith(bytes, _riff) &&
        _equalsAt(bytes, 8, _webp)) {
      return StickerImageFormat.webp;
    }
    return null;
  }

  /// Canonical extension including the leading dot.
  static String extensionFor(StickerImageFormat format) {
    switch (format) {
      case StickerImageFormat.png:
        return '.png';
      case StickerImageFormat.jpeg:
        return '.jpg';
      case StickerImageFormat.webp:
        return '.webp';
    }
  }

  static bool _startsWith(List<int> bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }

  static bool _equalsAt(List<int> bytes, int offset, List<int> value) {
    if (bytes.length < offset + value.length) return false;
    for (var i = 0; i < value.length; i++) {
      if (bytes[offset + i] != value[i]) return false;
    }
    return true;
  }
}
