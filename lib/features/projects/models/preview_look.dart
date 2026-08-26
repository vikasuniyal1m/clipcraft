// Filter presets, manual color adjustments, and visual effect ids.

import 'package:flutter/material.dart';

import 'filter_catalog.dart';

/// InShot-style color grade stored on the project.
class PreviewLook {
  const PreviewLook({
    this.filterPreset = 'Original',
    this.filterIntensity = 1.0,
    this.autoEnhance = 0,
    this.brightness = 0,
    this.contrast = 0,
    this.warmth = 0,
    this.tint = 0,
    this.saturation = 0,
    this.curve = 0,
    this.hsl = 0,
    this.fade = 0,
    this.highlights = 0,
    this.shadows = 0,
    this.sharpen = 0,
    this.vignette = 0,
    this.visualEffect,
  });

  factory PreviewLook.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const PreviewLook();
    return PreviewLook(
      filterPreset: json['filterPreset'] as String? ?? 'Original',
      filterIntensity: (json['filterIntensity'] as num?)?.toDouble() ?? 1.0,
      autoEnhance: (json['autoEnhance'] as num?)?.toDouble() ?? 0,
      brightness: (json['brightness'] as num?)?.toDouble() ?? 0,
      contrast: (json['contrast'] as num?)?.toDouble() ?? 0,
      warmth: (json['warmth'] as num?)?.toDouble() ?? 0,
      tint: (json['tint'] as num?)?.toDouble() ?? 0,
      saturation: (json['saturation'] as num?)?.toDouble() ?? 0,
      curve: (json['curve'] as num?)?.toDouble() ?? 0,
      hsl: (json['hsl'] as num?)?.toDouble() ?? 0,
      fade: (json['fade'] as num?)?.toDouble() ?? 0,
      highlights: (json['highlights'] as num?)?.toDouble() ?? 0,
      shadows: (json['shadows'] as num?)?.toDouble() ?? 0,
      sharpen: (json['sharpen'] as num?)?.toDouble() ?? 0,
      vignette: (json['vignette'] as num?)?.toDouble() ?? 0,
      visualEffect: json['visualEffect'] as String?,
    );
  }

  final String filterPreset;
  final double filterIntensity;
  final double autoEnhance;
  final double brightness;
  final double contrast;
  final double warmth;
  final double tint;
  final double saturation;
  final double curve;
  final double hsl;
  final double fade;
  final double highlights;
  final double shadows;
  final double sharpen;
  final double vignette;
  final String? visualEffect;

  Map<String, dynamic> toJson() => {
        'filterPreset': filterPreset,
        'filterIntensity': filterIntensity,
        'autoEnhance': autoEnhance,
        'brightness': brightness,
        'contrast': contrast,
        'warmth': warmth,
        'tint': tint,
        'saturation': saturation,
        'curve': curve,
        'hsl': hsl,
        'fade': fade,
        'highlights': highlights,
        'shadows': shadows,
        'sharpen': sharpen,
        'vignette': vignette,
        if (visualEffect != null) 'visualEffect': visualEffect,
      };

  PreviewLook copyWith({
    String? filterPreset,
    double? filterIntensity,
    double? autoEnhance,
    double? brightness,
    double? contrast,
    double? warmth,
    double? tint,
    double? saturation,
    double? curve,
    double? hsl,
    double? fade,
    double? highlights,
    double? shadows,
    double? sharpen,
    double? vignette,
    String? visualEffect,
    bool clearEffect = false,
  }) {
    return PreviewLook(
      filterPreset: filterPreset ?? this.filterPreset,
      filterIntensity: filterIntensity ?? this.filterIntensity,
      autoEnhance: autoEnhance ?? this.autoEnhance,
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      warmth: warmth ?? this.warmth,
      tint: tint ?? this.tint,
      saturation: saturation ?? this.saturation,
      curve: curve ?? this.curve,
      hsl: hsl ?? this.hsl,
      fade: fade ?? this.fade,
      highlights: highlights ?? this.highlights,
      shadows: shadows ?? this.shadows,
      sharpen: sharpen ?? this.sharpen,
      vignette: vignette ?? this.vignette,
      visualEffect: clearEffect ? null : (visualEffect ?? this.visualEffect),
    );
  }

  static const _identity = <double>[
    1, 0, 0, 0, 0,
    0, 1, 0, 0, 0,
    0, 0, 1, 0, 0,
    0, 0, 0, 1, 0,
  ];

  /// Color matrix for live preview (filters + manual sliders).
  ///
  /// [filterIntensity] blends **only** the preset toward identity so Adjust
  /// sliders stay effective even when intensity is 0.
  List<double> colorMatrix() {
    final intensity = filterIntensity.clamp(0.0, 1.0);
    final preset = _lerpMatrix(_identity, filterMatrix(filterPreset), intensity);

    final b = (brightness + autoEnhance * 0.15).clamp(-1.0, 1.0);
    final c = 1.0 + contrast.clamp(-1.0, 1.0);
    final s = 1.0 + saturation.clamp(-1.0, 1.0);
    final warm = warmth.clamp(-1.0, 1.0);
    final t = tint.clamp(-1.0, 1.0);
    final fadeAmt = fade.clamp(0.0, 1.0);
    final curveAmt = 1.0 + curve.clamp(-1.0, 1.0) * 0.15;
    final hslShift = hsl.clamp(-1.0, 1.0);
    final high = highlights.clamp(-1.0, 1.0);
    final shadow = shadows.clamp(-1.0, 1.0);
    final sharp = sharpen.clamp(-1.0, 1.0);
    // Soft global darken used when a dedicated vignette overlay is unavailable
    // (export / FFmpeg). Preview may also draw a radial vignette on top.
    final vig = vignette.clamp(0.0, 1.0);

    const lumR = 0.2126, lumG = 0.7152, lumB = 0.0722;
    final sr = (1 - s) * lumR;
    final sg = (1 - s) * lumG;
    final sb = (1 - s) * lumB;
    final tR = 0.15 * t;
    final tG = -0.08 * t;
    final tB = 0.15 * t;
    final wR = 0.18 * warm;
    final wB = -0.18 * warm;
    final fadeLift = 0.22 * fadeAmt;
    final toneLift = (shadow * 18) - (high * 12);
    final toneGain = 1.0 + (high * 0.08) - (shadow * 0.06) + (sharp * 0.12);
    final vigDark = -vig * 22.0;

    final manual = <double>[
      (sr + s) * c * curveAmt * toneGain + wR,
      sg * c * toneGain,
      sb * c * toneGain + tB,
      0,
      (b * 40) + fadeLift * 255 + toneLift + vigDark,
      sr * c * toneGain + tR,
      (sg + s) * c * curveAmt * toneGain + tG,
      sb * c * toneGain,
      0,
      (b * 40) + fadeLift * 255 + toneLift + vigDark,
      sr * c * toneGain + hslShift * 8,
      sg * c * toneGain,
      (sb + s) * c * curveAmt * toneGain + wB,
      0,
      (b * 40) + fadeLift * 255 + toneLift + vigDark,
      0,
      0,
      0,
      1,
      0,
    ];

    // Apply adjustments after the intensity-scaled preset.
    return _multiply5(preset, manual);
  }

  /// Linear interpolation between two color matrices.
  static List<double> _lerpMatrix(List<double> a, List<double> b, double t) {
    return List.generate(20, (i) => a[i] + (b[i] - a[i]) * t);
  }

  /// Builds a grade matrix from Filter-catalog style parameters.
  static List<double> matrixFromParameters({
    double brightness = 0,
    double contrast = 0,
    double saturation = 0,
    double warmth = 0,
    double tint = 0,
    double fade = 0,
  }) {
    final b = brightness.clamp(-1.0, 1.0);
    final c = 1.0 + contrast.clamp(-1.0, 1.0);
    final s = 1.0 + saturation.clamp(-1.0, 1.0);
    final warm = warmth.clamp(-1.0, 1.0);
    final t = tint.clamp(-1.0, 1.0);
    final fadeAmt = fade.clamp(0.0, 1.0);

    const lumR = 0.2126, lumG = 0.7152, lumB = 0.0722;
    final sr = (1 - s) * lumR;
    final sg = (1 - s) * lumG;
    final sb = (1 - s) * lumB;
    final fadeLift = 0.22 * fadeAmt;

    return <double>[
      (sr + s) * c + 0.18 * warm,
      sg * c,
      sb * c + 0.15 * t,
      0,
      (b * 40) + fadeLift * 255,
      sr * c + 0.15 * t,
      (sg + s) * c - 0.08 * t,
      sb * c,
      0,
      (b * 40) + fadeLift * 255,
      sr * c,
      sg * c,
      (sb + s) * c - 0.18 * warm,
      0,
      (b * 40) + fadeLift * 255,
      0,
      0,
      0,
      1,
      0,
    ];
  }

  /// True greyscale (Rec. 709 luminance).
  static const blackAndWhiteMatrix = <double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 1, 0,
  ];

  /// Preset matrix for [name]. Catalog filters use [FilterCatalog.parameters].
  static List<double> filterMatrix(String name) {
    final spec = FilterCatalog.getByName(name);
    if (spec != null) {
      if (spec.id == 'original') return _identity;
      final p = spec.parameters;
      if (spec.id == 'bw') {
        // True greyscale, then catalog brightness/contrast.
        return _multiply5(
          blackAndWhiteMatrix,
          matrixFromParameters(
            brightness: p.brightness,
            contrast: p.contrast,
          ),
        );
      }
      return matrixFromParameters(
        brightness: p.brightness,
        contrast: p.contrast,
        saturation: p.saturation,
        warmth: p.warmth,
        tint: p.tint,
        fade: p.fade,
      );
    }

    // Legacy filters for older saved projects.
    switch (name) {
      case 'Pink':
        return _gain(1.12, 0.92, 1.08, lift: 8);
      case 'Latte':
        return _gain(1.08, 1.02, 0.88, lift: 10);
      case 'Lunar':
        return _gain(0.92, 0.95, 1.12, lift: 4);
      case 'Skin':
        return _gain(1.1, 1.02, 0.94, lift: 6);
      case 'Jade':
        return _gain(0.9, 1.12, 1.0, lift: 4);
      case 'Foodie':
        return _gain(1.18, 1.08, 0.9, lift: 8);
      case 'Clear':
        return _gain(1.06, 1.06, 1.08, lift: 4);
      case 'Bright Retro':
        return _gain(1.15, 1.0, 0.85, lift: 14);
      case 'Miss Barn':
        return _gain(1.08, 0.9, 0.72, lift: 18);
      case 'Festive':
        return _gain(1.2, 0.95, 0.95, lift: 10);
      case 'Moody':
        return _gain(0.88, 0.9, 1.05, lift: -6);
      case 'Cream':
        return _gain(1.08, 1.04, 0.92, lift: 14);
      case 'Amber':
        return _gain(1.16, 1.0, 0.78, lift: 10);
      case 'Dreamy':
        return _gain(1.05, 1.0, 1.12, lift: 16);
      case 'Fresh Film':
        return _gain(1.04, 1.08, 0.98, lift: 8);
      case 'Duo':
        return _gain(1.1, 0.88, 1.15, lift: 4);
      case 'Plum Breeze':
        return _gain(1.08, 0.9, 1.18, lift: 6);
      default:
        return _identity;
    }
  }

  static List<double> _gain(double r, double g, double b, {double lift = 0}) {
    return <double>[
      r, 0, 0, 0, lift,
      0, g, 0, 0, lift,
      0, 0, b, 0, lift,
      0, 0, 0, 1, 0,
    ];
  }

  static List<double> _multiply5(List<double> a, List<double> b) {
    final out = List<double>.filled(20, 0);
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 5; col++) {
        var sum = 0.0;
        for (var k = 0; k < 4; k++) {
          sum += a[row * 5 + k] * b[k * 5 + col];
        }
        if (col == 4) sum += a[row * 5 + 4];
        out[row * 5 + col] = sum;
      }
    }
    return out;
  }
}

/// Visual effect catalog (temporary live preview).
class VisualEffectSpec {
  const VisualEffectSpec({
    required this.id,
    required this.category,
    required this.label,
    required this.color,
  });

  final String id;
  final String category;
  final String label;
  final Color color;
}

const visualEffectCategories = <String>[
  'Effects',
  'Basic',
  'Glitch',
  'Film',
  'Blur',
  'Beats/Shake',
  'Analog',
  'Split',
  'Retro',
  'Lens',
  'More',
];

const visualEffectCatalog = <VisualEffectSpec>[
  // Primary checklist effects
  VisualEffectSpec(id: 'none', category: 'Effects', label: 'None', color: Color(0xFF9CA3AF)),
  VisualEffectSpec(id: 'blur', category: 'Effects', label: 'Blur', color: Color(0xFF93C5FD)),
  VisualEffectSpec(id: 'glitch', category: 'Effects', label: 'Glitch', color: Color(0xFF22D3EE)),
  VisualEffectSpec(id: 'shake', category: 'Effects', label: 'Shake', color: Color(0xFFF43F5E)),
  VisualEffectSpec(id: 'flash', category: 'Effects', label: 'Flash', color: Color(0xFFF8FAFC)),
  VisualEffectSpec(id: 'noise', category: 'Effects', label: 'Noise', color: Color(0xFFA8A29E)),
  VisualEffectSpec(id: 'rgb', category: 'Effects', label: 'RGB', color: Color(0xFF06B6D4)),
  VisualEffectSpec(id: 'zoom', category: 'Effects', label: 'Zoom', color: Color(0xFF8B5CF6)),
  VisualEffectSpec(id: 'distortion', category: 'Effects', label: 'Distort', color: Color(0xFFC084FC)),
  VisualEffectSpec(id: 'light', category: 'Effects', label: 'Light', color: Color(0xFFFDE68A)),
  // Legacy / extra
  VisualEffectSpec(id: 'vivid', category: 'Basic', label: 'Vivid', color: Color(0xFFF97316)),
  VisualEffectSpec(id: 'scan', category: 'Glitch', label: 'Scan', color: Color(0xFF818CF8)),
  VisualEffectSpec(id: 'grain', category: 'Film', label: 'Grain', color: Color(0xFFA8A29E)),
  VisualEffectSpec(id: 'glass', category: 'Blur', label: 'Frost', color: Color(0xFF67E8F9)),
  VisualEffectSpec(id: 'vibrate', category: 'Beats/Shake', label: 'Pulse', color: Color(0xFFE879F9)),
  VisualEffectSpec(id: 'vhs', category: 'Analog', label: 'VHS', color: Color(0xFFFB7185)),
  VisualEffectSpec(id: 'mirror', category: 'Split', label: 'Mirror', color: Color(0xFF34D399)),
  VisualEffectSpec(id: 'sepia', category: 'Retro', label: 'Sepia', color: Color(0xFFD97706)),
  VisualEffectSpec(id: 'polaroid', category: 'Retro', label: 'Polaroid', color: Color(0xFFFBBF24)),
  VisualEffectSpec(id: 'flare', category: 'Lens', label: 'Flare', color: Color(0xFFFDE68A)),
  VisualEffectSpec(id: 'sparkle', category: 'More', label: 'Sparkle', color: Color(0xFFF472B6)),
  VisualEffectSpec(id: 'net', category: 'More', label: 'Mesh', color: Color(0xFFA3E635)),
  VisualEffectSpec(id: 'pop', category: 'More', label: 'Pop', color: Color(0xFFFB923C)),
  VisualEffectSpec(id: 'confetti', category: 'More', label: 'Glow', color: Color(0xFFFACC15)),
  VisualEffectSpec(id: 'warp', category: 'More', label: 'Warp', color: Color(0xFFC084FC)),
];

const filterPresetNames = <String>[
  'Original',
  'Bright',
  'Pink',
  'Latte',
  'Vintage',
  'Lunar',
  'Skin',
  'Jade',
  'Foodie',
  'Clear',
  'Bright Retro',
  'Miss Barn',
  'Festive',
  'Moody',
  'Cream',
  'Amber',
  'Dreamy',
  'Fresh Film',
  'Duo',
  'Plum Breeze',
];
