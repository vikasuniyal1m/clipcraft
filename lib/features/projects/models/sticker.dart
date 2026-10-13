// Sticker model for catalog and timeline.

/// Sticker categories available in the editor.
enum StickerCategory {
  trending,
  funny,
  love,
  celebration,
  reaction,
  emoji,
  gif,
  arrows,
  shapes,
  seasonal,
  myStickers,
  lottie,
}

/// Sticker type (static image, animated GIF, emoji, or a vector Lottie
/// animation).
enum StickerType {
  image,
  gif,
  emoji,
  lottie,
}

/// A sticker asset that can be added to the timeline.
class Sticker {
  const Sticker({
    required this.id,
    required this.name,
    required this.source,
    required this.thumbnail,
    required this.category,
    required this.type,
    this.isAnimated = false,
    this.metadata,
  });

  /// Creates a sticker from JSON.
  factory Sticker.fromJson(Map<String, dynamic> json) {
    return Sticker(
      id: json['id'] as String,
      name: json['name'] as String,
      source: json['source'] as String,
      thumbnail: json['thumbnail'] as String? ?? json['source'] as String,
      category: _parseCategory(json['category'] as String? ?? 'trending'),
      type: _parseType(json['type'] as String? ?? 'image'),
      isAnimated: json['isAnimated'] as bool? ?? false,
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }

  /// Serializes to JSON.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'source': source,
      'thumbnail': thumbnail,
      'category': category.name,
      'type': type.name,
      'isAnimated': isAnimated,
      if (metadata != null) 'metadata': metadata,
    };
  }

  /// Unique identifier for the sticker.
  final String id;

  /// Display name of the sticker.
  final String name;

  /// URL or path to the full sticker asset.
  final String source;

  /// URL or path to the thumbnail preview.
  final String thumbnail;

  /// Category for filtering/organization.
  final StickerCategory category;

  /// Type of sticker (image, GIF, emoji).
  final StickerType type;

  /// Whether the sticker is animated (GIF).
  final bool isAnimated;

  /// Additional metadata (optional).
  final Map<String, dynamic>? metadata;

  /// Whether this catalog item is an animated GIF sticker.
  bool get isGif => type == StickerType.gif;

  /// Whether this catalog item is a unicode emoji sticker.
  bool get isEmoji => type == StickerType.emoji;

  /// Whether this catalog item is a bundled Lottie (vector) animation.
  bool get isLottie => type == StickerType.lottie;

  /// Whether [source] is a sandboxed image file (imported custom sticker).
  bool get isLocalFile {
    if (isEmoji) return false;
    final path = source;
    if (path.isEmpty) return false;
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return false;
    }
    if (path.startsWith('assets/')) return false;
    return true;
  }

  /// Stable catalog id for a unicode glyph.
  static String idForGlyph(String glyph) {
    final hex = glyph.runes.map((r) => r.toRadixString(16)).join('_');
    return 'emoji_$hex';
  }

  /// Returns a copy with optional overrides.
  Sticker copyWith({
    String? id,
    String? name,
    String? source,
    String? thumbnail,
    StickerCategory? category,
    StickerType? type,
    bool? isAnimated,
    Map<String, dynamic>? metadata,
  }) {
    return Sticker(
      id: id ?? this.id,
      name: name ?? this.name,
      source: source ?? this.source,
      thumbnail: thumbnail ?? this.thumbnail,
      category: category ?? this.category,
      type: type ?? this.type,
      isAnimated: isAnimated ?? this.isAnimated,
      metadata: metadata ?? this.metadata,
    );
  }

  /// Parses category from string.
  static StickerCategory _parseCategory(String value) {
    return StickerCategory.values.firstWhere(
      (cat) => cat.name == value,
      orElse: () => StickerCategory.trending,
    );
  }

  /// Parses type from string.
  static StickerType _parseType(String value) {
    return StickerType.values.firstWhere(
      (type) => type.name == value,
      orElse: () => StickerType.image,
    );
  }

  /// Display label for category.
  String get categoryLabel {
    switch (category) {
      case StickerCategory.trending:
        return 'Trending';
      case StickerCategory.funny:
        return 'Funny';
      case StickerCategory.love:
        return 'Love';
      case StickerCategory.celebration:
        return 'Celebration';
      case StickerCategory.reaction:
        return 'Reaction';
      case StickerCategory.emoji:
        return 'Emoji';
      case StickerCategory.gif:
        return 'GIF';
      case StickerCategory.arrows:
        return 'Arrows';
      case StickerCategory.shapes:
        return 'Shapes';
      case StickerCategory.seasonal:
        return 'Seasonal';
      case StickerCategory.myStickers:
        return 'My Stickers';
      case StickerCategory.lottie:
        return 'Animated';
    }
  }

  /// Display label for type.
  String get typeLabel {
    switch (type) {
      case StickerType.image:
        return 'Image';
      case StickerType.gif:
        return 'GIF';
      case StickerType.emoji:
        return 'Emoji';
      case StickerType.lottie:
        return 'Lottie';
    }
  }
}
