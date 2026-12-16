// Per-clip filter preset + color adjustments (persisted on [VideoClip]).

import 'curve_point.dart';
import 'hsl_bands.dart';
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
    this.hue = 0,
    this.highlights = 0,
    this.shadows = 0,
    this.sharpen = 0,
    this.fade = 0,
    this.vignette = 0,
    this.beauty = 0,
    this.lutPath,
    this.curvePoints = kIdentityCurve,
    this.hslBands = HslBandsState.identity,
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
      hue: (json['hue'] as num?)?.toDouble() ?? 0,
      highlights: (json['highlights'] as num?)?.toDouble() ?? 0,
      shadows: (json['shadows'] as num?)?.toDouble() ?? 0,
      sharpen: (json['sharpen'] as num?)?.toDouble() ?? 0,
      fade: (json['fade'] as num?)?.toDouble() ?? 0,
      vignette: (json['vignette'] as num?)?.toDouble() ?? 0,
      beauty: (json['beauty'] as num?)?.toDouble() ?? 0,
      lutPath: json['lutPath'] as String?,
      curvePoints: curvePointsFromJson(json['curvePoints']),
      hslBands: HslBandsState.fromJson(json['hslBands']),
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

  /// Hue / HSL shift (−1…+1); maps to [PreviewLook.hsl].
  final double hue;

  final double highlights;
  final double shadows;
  final double sharpen;
  final double fade;
  final double vignette;

  /// Soft beauty / skin smooth proxy (0…1) — mild blur + soft lift on export.
  final double beauty;

  /// Optional local `.cube` LUT path (baked in exporters / photo pipeline).
  final String? lutPath;

  /// Master tone curve — identity (straight line) means no-op. Export bakes
  /// this exactly via FFmpeg's `curves` filter; preview applies a close
  /// shadows/highlights/contrast approximation (see [toPreviewLook]), since
  /// Flutter's [ColorFilter.matrix] can't express a true non-linear curve.
  final List<CurvePoint> curvePoints;

  /// Per-color HSL bands (Red…Magenta). Export bakes via a generated `.cube`
  /// LUT; preview approximates via [HslBandsState.previewApproximation].
  final HslBandsState hslBands;

  bool get isIdentity => this == identity;

  bool get hasCurve => !isIdentityCurve(curvePoints);

  Map<String, dynamic> toJson() => {
        'filterId': filterId,
        'intensity': intensity,
        'brightness': brightness,
        'contrast': contrast,
        'saturation': saturation,
        'exposure': exposure,
        'temperature': temperature,
        'tint': tint,
        'hue': hue,
        'highlights': highlights,
        'shadows': shadows,
        'sharpen': sharpen,
        'fade': fade,
        'vignette': vignette,
        'beauty': beauty,
        if (lutPath != null) 'lutPath': lutPath,
        'curvePoints': curvePointsToJson(curvePoints),
        if (!hslBands.isIdentity) 'hslBands': hslBands.toJson(),
      };

  /// Maps onto [PreviewLook] so existing [PreviewLook.colorMatrix] works.
  ///
  /// [filterPresetName] is the display name used by [PreviewLook.filterMatrix]
  /// (e.g. `Cinematic`). [visualEffect] stays project-level.
  PreviewLook toPreviewLook({
    required String filterPresetName,
    String? visualEffect,
  }) {
    // Flutter's ColorFilter.matrix is linear and can't render a true
    // non-linear tone curve, so preview approximates it: sample the curve's
    // lift at the shadow/highlight quartiles (vs. the identity line) and
    // fold that into the existing highlights/shadows/contrast terms, which
    // already drive the live matrix. Export instead bakes the exact curve
    // via FFmpeg's `curves` filter (see `curves_export.dart`).
    var previewHighlights = highlights;
    var previewShadows = shadows;
    var previewContrast = contrast;
    if (hasCurve) {
      final shadowLift = evaluateCurveAt(curvePoints, 0.25) - 0.25;
      final highlightLift = evaluateCurveAt(curvePoints, 0.75) - 0.75;
      previewShadows =
          (shadows + shadowLift * 4).clamp(-1.0, 1.0);
      previewHighlights =
          (highlights + highlightLift * 4).clamp(-1.0, 1.0);
      previewContrast =
          (contrast + (highlightLift - shadowLift) * 2).clamp(-1.0, 1.0);
    }

    final hslApprox = hslBands.previewApproximation();

    final beautyAmt = beauty.clamp(0.0, 1.0);
    return PreviewLook(
      filterPreset: filterPresetName,
      filterIntensity: intensity.clamp(0.0, 1.0),
      autoEnhance: exposure,
      brightness: (brightness + 0.06 * beautyAmt).clamp(-1.0, 1.0),
      contrast: (previewContrast - 0.04 * beautyAmt).clamp(-1.0, 1.0),
      saturation: (saturation + hslApprox.$2 - 0.05 * beautyAmt).clamp(-1.0, 1.0),
      warmth: (temperature + 0.04 * beautyAmt).clamp(-1.0, 1.0),
      tint: tint,
      hsl: (hue + hslApprox.$1).clamp(-1.0, 1.0),
      fade: fade,
      highlights: previewHighlights,
      shadows: previewShadows,
      sharpen: (sharpen - 0.15 * beautyAmt).clamp(-1.0, 1.0),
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
    double? hue,
    double? highlights,
    double? shadows,
    double? sharpen,
    double? fade,
    double? vignette,
    double? beauty,
    String? lutPath,
    bool clearLutPath = false,
    List<CurvePoint>? curvePoints,
    HslBandsState? hslBands,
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
      hue: hue ?? this.hue,
      highlights: highlights ?? this.highlights,
      shadows: shadows ?? this.shadows,
      sharpen: sharpen ?? this.sharpen,
      fade: fade ?? this.fade,
      vignette: vignette ?? this.vignette,
      beauty: beauty ?? this.beauty,
      lutPath: clearLutPath ? null : (lutPath ?? this.lutPath),
      curvePoints: curvePoints ?? this.curvePoints,
      hslBands: hslBands ?? this.hslBands,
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
        other.hue == hue &&
        other.highlights == highlights &&
        other.shadows == shadows &&
        other.sharpen == sharpen &&
        other.fade == fade &&
        other.vignette == vignette &&
        other.beauty == beauty &&
        other.lutPath == lutPath &&
        _listEquals(other.curvePoints, curvePoints) &&
        other.hslBands == hslBands;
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
        hue,
        highlights,
        shadows,
        sharpen,
        fade,
        vignette,
        beauty,
        lutPath,
        Object.hashAll(curvePoints),
        hslBands,
      );
}

bool _listEquals(List<CurvePoint> a, List<CurvePoint> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
