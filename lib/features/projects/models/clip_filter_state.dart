// Per-clip filter preset + color adjustments (persisted on [VideoClip]).

import 'preview_look.dart';

/// Filter id + intensity + all Adjust sliders for one timeline clip.
class ClipFilterState {
  const ClipFilterState({
    this.filterId = 'original',
    this.intensity = 1.0,
    this.brightness = 0,
    this.contrast = 0,
    this.saturation = 0,
    this.exposure = 0,
    this.temperature = 0,
    this.tint = 0,
    this.highlights = 0,
    this.shadows = 0,
    this.sharpen = 0,
    this.fade = 0,
    this.vignette = 0,
  });

  /// Parses from clip JSON `filter` object (or empty defaults).
  factory ClipFilterState.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ClipFilterState();
    return ClipFilterState(
      filterId: json['filterId'] as String? ?? 'original',
      intensity: (json['intensity'] as num?)?.toDouble() ?? 1.0,
      brightness: (json['brightness'] as num?)?.toDouble() ?? 0,
      contrast: (json['contrast'] as num?)?.toDouble() ?? 0,
      saturation: (json['saturation'] as num?)?.toDouble() ?? 0,
      exposure: (json['exposure'] as num?)?.toDouble() ?? 0,
      temperature: (json['temperature'] as num?)?.toDouble() ?? 0,
      tint: (json['tint'] as num?)?.toDouble() ?? 0,
      highlights: (json['highlights'] as num?)?.toDouble() ?? 0,
      shadows: (json['shadows'] as num?)?.toDouble() ?? 0,
      sharpen: (json['sharpen'] as num?)?.toDouble() ?? 0,
      fade: (json['fade'] as num?)?.toDouble() ?? 0,
      vignette: (json['vignette'] as num?)?.toDouble() ?? 0,
    );
  }

  /// Migrates legacy flat `tint` on clip JSON into a full state.
  factory ClipFilterState.fromLegacyClipJson(Map<String, dynamic> json) {
    if (json['filter'] is Map) {
      return ClipFilterState.fromJson(
        Map<String, dynamic>.from(json['filter'] as Map),
      );
    }
    return ClipFilterState(
      tint: (json['tint'] as num?)?.toDouble() ?? 0,
    );
  }

  static const identity = ClipFilterState();

  /// Catalog filter id (`original`, `cinematic`, …).
  final String filterId;

  /// Filter preset strength (0…1).
  final double intensity;

  final double brightness;
  final double contrast;
  final double saturation;

  /// Exposure / auto-enhance style lift (−1…+1).
  final double exposure;

  /// Cool ↔ warm (−1…+1); maps to [PreviewLook.warmth].
  final double temperature;

  /// Green ↔ magenta (−1…+1).
  final double tint;

  final double highlights;
  final double shadows;
  final double sharpen;
  final double fade;
  final double vignette;

  bool get isIdentity => this == identity;

  Map<String, dynamic> toJson() => {
        'filterId': filterId,
        'intensity': intensity,
        'brightness': brightness,
        'contrast': contrast,
        'saturation': saturation,
        'exposure': exposure,
        'temperature': temperature,
        'tint': tint,
        'highlights': highlights,
        'shadows': shadows,
        'sharpen': sharpen,
        'fade': fade,
        'vignette': vignette,
      };

  /// Maps onto [PreviewLook] so existing [PreviewLook.colorMatrix] works.
  ///
  /// [filterPresetName] is the display name used by [PreviewLook.filterMatrix]
  /// (e.g. `Cinematic`). [visualEffect] stays project-level.
  PreviewLook toPreviewLook({
    required String filterPresetName,
    String? visualEffect,
  }) {
    return PreviewLook(
      filterPreset: filterPresetName,
      filterIntensity: intensity.clamp(0.0, 1.0),
      autoEnhance: exposure,
      brightness: brightness,
      contrast: contrast,
      saturation: saturation,
      warmth: temperature,
      tint: tint,
      fade: fade,
      highlights: highlights,
      shadows: shadows,
      sharpen: sharpen,
      vignette: vignette,
      visualEffect: visualEffect,
    );
  }

  ClipFilterState copyWith({
    String? filterId,
    double? intensity,
    double? brightness,
    double? contrast,
    double? saturation,
    double? exposure,
    double? temperature,
    double? tint,
    double? highlights,
    double? shadows,
    double? sharpen,
    double? fade,
    double? vignette,
  }) {
    return ClipFilterState(
      filterId: filterId ?? this.filterId,
      intensity: intensity ?? this.intensity,
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      saturation: saturation ?? this.saturation,
      exposure: exposure ?? this.exposure,
      temperature: temperature ?? this.temperature,
      tint: tint ?? this.tint,
      highlights: highlights ?? this.highlights,
      shadows: shadows ?? this.shadows,
      sharpen: sharpen ?? this.sharpen,
      fade: fade ?? this.fade,
      vignette: vignette ?? this.vignette,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ClipFilterState &&
        other.filterId == filterId &&
        other.intensity == intensity &&
        other.brightness == brightness &&
        other.contrast == contrast &&
        other.saturation == saturation &&
        other.exposure == exposure &&
        other.temperature == temperature &&
        other.tint == tint &&
        other.highlights == highlights &&
        other.shadows == shadows &&
        other.sharpen == sharpen &&
        other.fade == fade &&
        other.vignette == vignette;
  }

  @override
  int get hashCode => Object.hash(
        filterId,
        intensity,
        brightness,
        contrast,
        saturation,
        exposure,
        temperature,
        tint,
        highlights,
        shadows,
        sharpen,
        fade,
        vignette,
      );
}
