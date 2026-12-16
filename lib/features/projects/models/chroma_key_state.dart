// Per-clip / per-PIP chroma key (green screen) settings.

/// What replaces the keyed-out pixels once the background is removed.
///
/// A PIP layer is composited over the video below it, so its holes can stay
/// truly transparent. A main video clip has nothing behind it, so its holes
/// have to be filled with something.
enum ChromaFill {
  /// Keep the alpha channel. Only meaningful for overlays.
  transparent,

  /// Flatten the holes onto [ChromaKeyState.fillColor].
  color,

  /// Composite a still / plate image behind the keyed subject.
  image,
}

/// Colour-key background removal for one clip or overlay.
///
/// [keyColor] and [fillColor] are opaque ARGB ints, matching how the rest of
/// the editor persists colours. [similarity] decides how far a pixel may sit
/// from the key colour and still be removed; [blend] softens the resulting
/// edge so hair and motion blur do not turn into a hard cutout line.
class ChromaKeyState {
  const ChromaKeyState({
    this.enabled = false,
    this.keyColor = kDefaultChromaKeyColor,
    this.similarity = 0.30,
    this.blend = 0.10,
    this.fill = ChromaFill.transparent,
    this.fillColor = 0xFF000000,
    this.fillImagePath,
  });

  factory ChromaKeyState.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ChromaKeyState();
    return ChromaKeyState(
      enabled: json['enabled'] as bool? ?? false,
      keyColor: (json['keyColor'] as num?)?.toInt() ?? kDefaultChromaKeyColor,
      similarity: (json['similarity'] as num?)?.toDouble() ?? 0.30,
      blend: (json['blend'] as num?)?.toDouble() ?? 0.10,
      fill: _fillFromName(json['fill'] as String?),
      fillColor: (json['fillColor'] as num?)?.toInt() ?? 0xFF000000,
      fillImagePath: json['fillImagePath'] as String?,
    );
  }

  static const ChromaKeyState off = ChromaKeyState();

  /// Whether the key is applied on export.
  final bool enabled;

  /// Opaque ARGB colour that gets removed.
  final int keyColor;

  /// How much a pixel may differ from [keyColor] and still be keyed (0…1).
  final double similarity;

  /// Edge softness (0…1). 0 is a hard cut.
  final double blend;

  /// What fills the removed pixels.
  final ChromaFill fill;

  /// Opaque ARGB fill used when [fill] is [ChromaFill.color].
  final int fillColor;

  /// Local image plate used when [fill] is [ChromaFill.image].
  final String? fillImagePath;

  /// True only when the key should actually change the output.
  bool get isActive => enabled;

  /// [similarity] clamped to the range FFmpeg accepts.
  double get safeSimilarity => similarity.clamp(0.01, 1.0);

  /// [blend] clamped to the range FFmpeg accepts.
  double get safeBlend => blend.clamp(0.0, 1.0);

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'keyColor': keyColor,
        'similarity': similarity,
        'blend': blend,
        'fill': fill.name,
        'fillColor': fillColor,
        if (fillImagePath != null) 'fillImagePath': fillImagePath,
      };

  ChromaKeyState copyWith({
    bool? enabled,
    int? keyColor,
    double? similarity,
    double? blend,
    ChromaFill? fill,
    int? fillColor,
    String? fillImagePath,
    bool clearFillImagePath = false,
  }) {
    return ChromaKeyState(
      enabled: enabled ?? this.enabled,
      keyColor: keyColor ?? this.keyColor,
      similarity: similarity ?? this.similarity,
      blend: blend ?? this.blend,
      fill: fill ?? this.fill,
      fillColor: fillColor ?? this.fillColor,
      fillImagePath: clearFillImagePath
          ? null
          : (fillImagePath ?? this.fillImagePath),
    );
  }

  static ChromaFill _fillFromName(String? name) {
    for (final value in ChromaFill.values) {
      if (value.name == name) return value;
    }
    return ChromaFill.transparent;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ChromaKeyState &&
        other.enabled == enabled &&
        other.keyColor == keyColor &&
        other.similarity == similarity &&
        other.blend == blend &&
        other.fill == fill &&
        other.fillColor == fillColor &&
        other.fillImagePath == fillImagePath;
  }

  @override
  int get hashCode => Object.hash(
        enabled,
        keyColor,
        similarity,
        blend,
        fill,
        fillColor,
        fillImagePath,
      );
}

/// Studio green, the default key colour.
const int kDefaultChromaKeyColor = 0xFF00B140;

/// Key colour presets offered in the Cutout panel.
const List<({String label, int color})> kChromaKeyPresets = [
  (label: 'Green', color: kDefaultChromaKeyColor),
  (label: 'Blue', color: 0xFF0047BB),
  (label: 'Black', color: 0xFF000000),
  (label: 'White', color: 0xFFFFFFFF),
];

/// Formats an ARGB int as the `0xRRGGBB` literal FFmpeg colour filters expect.
String ffmpegHexColor(int argb) {
  final rgb = argb & 0xFFFFFF;
  return '0x${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}
