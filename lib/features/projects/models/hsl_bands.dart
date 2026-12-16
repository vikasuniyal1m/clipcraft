// Per-color HSL band adjustments (InShot-style selective color grading).

import 'dart:math' as math;

/// One selective color band with independent H / S / L offsets (−1…+1).
class HslBandAdjustment {
  const HslBandAdjustment({
    this.hue = 0,
    this.saturation = 0,
    this.luminance = 0,
  });

  factory HslBandAdjustment.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const HslBandAdjustment();
    return HslBandAdjustment(
      hue: ((json['h'] as num?)?.toDouble() ?? 0).clamp(-1.0, 1.0),
      saturation: ((json['s'] as num?)?.toDouble() ?? 0).clamp(-1.0, 1.0),
      luminance: ((json['l'] as num?)?.toDouble() ?? 0).clamp(-1.0, 1.0),
    );
  }

  final double hue;
  final double saturation;
  final double luminance;

  bool get isIdentity =>
      hue.abs() < 0.001 && saturation.abs() < 0.001 && luminance.abs() < 0.001;

  Map<String, dynamic> toJson() => {
        'h': hue,
        's': saturation,
        'l': luminance,
      };

  HslBandAdjustment copyWith({
    double? hue,
    double? saturation,
    double? luminance,
  }) {
    return HslBandAdjustment(
      hue: (hue ?? this.hue).clamp(-1.0, 1.0),
      saturation: (saturation ?? this.saturation).clamp(-1.0, 1.0),
      luminance: (luminance ?? this.luminance).clamp(-1.0, 1.0),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HslBandAdjustment &&
        other.hue == hue &&
        other.saturation == saturation &&
        other.luminance == luminance;
  }

  @override
  int get hashCode => Object.hash(hue, saturation, luminance);
}

/// Catalog of 8 InShot-style selective color bands (center hue in degrees).
enum HslBandId {
  red(0, 'Red', 0xFFEF4444),
  orange(30, 'Orange', 0xFFF97316),
  yellow(60, 'Yellow', 0xFFEAB308),
  green(120, 'Green', 0xFF22C55E),
  aqua(180, 'Aqua', 0xFF06B6D4),
  blue(240, 'Blue', 0xFF3B82F6),
  purple(270, 'Purple', 0xFFA855F7),
  magenta(300, 'Magenta', 0xFFEC4899);

  const HslBandId(this.centerDegrees, this.label, this.swatchArgb);

  final double centerDegrees;
  final String label;
  final int swatchArgb;
}

/// Full 8-band HSL grade. Identity when every band is zero.
class HslBandsState {
  const HslBandsState({
    this.red = const HslBandAdjustment(),
    this.orange = const HslBandAdjustment(),
    this.yellow = const HslBandAdjustment(),
    this.green = const HslBandAdjustment(),
    this.aqua = const HslBandAdjustment(),
    this.blue = const HslBandAdjustment(),
    this.purple = const HslBandAdjustment(),
    this.magenta = const HslBandAdjustment(),
  });

  factory HslBandsState.fromJson(Object? raw) {
    if (raw is! Map) return const HslBandsState();
    final json = Map<String, dynamic>.from(raw);
    return HslBandsState(
      red: HslBandAdjustment.fromJson(_asMap(json['red'])),
      orange: HslBandAdjustment.fromJson(_asMap(json['orange'])),
      yellow: HslBandAdjustment.fromJson(_asMap(json['yellow'])),
      green: HslBandAdjustment.fromJson(_asMap(json['green'])),
      aqua: HslBandAdjustment.fromJson(_asMap(json['aqua'])),
      blue: HslBandAdjustment.fromJson(_asMap(json['blue'])),
      purple: HslBandAdjustment.fromJson(_asMap(json['purple'])),
      magenta: HslBandAdjustment.fromJson(_asMap(json['magenta'])),
    );
  }

  static Map<String, dynamic>? _asMap(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  static const identity = HslBandsState();

  final HslBandAdjustment red;
  final HslBandAdjustment orange;
  final HslBandAdjustment yellow;
  final HslBandAdjustment green;
  final HslBandAdjustment aqua;
  final HslBandAdjustment blue;
  final HslBandAdjustment purple;
  final HslBandAdjustment magenta;

  HslBandAdjustment band(HslBandId id) => switch (id) {
        HslBandId.red => red,
        HslBandId.orange => orange,
        HslBandId.yellow => yellow,
        HslBandId.green => green,
        HslBandId.aqua => aqua,
        HslBandId.blue => blue,
        HslBandId.purple => purple,
        HslBandId.magenta => magenta,
      };

  bool get isIdentity => HslBandId.values.every((id) => band(id).isIdentity);

  Map<String, dynamic> toJson() => {
        'red': red.toJson(),
        'orange': orange.toJson(),
        'yellow': yellow.toJson(),
        'green': green.toJson(),
        'aqua': aqua.toJson(),
        'blue': blue.toJson(),
        'purple': purple.toJson(),
        'magenta': magenta.toJson(),
      };

  HslBandsState copyWithBand(HslBandId id, HslBandAdjustment value) {
    return HslBandsState(
      red: id == HslBandId.red ? value : red,
      orange: id == HslBandId.orange ? value : orange,
      yellow: id == HslBandId.yellow ? value : yellow,
      green: id == HslBandId.green ? value : green,
      aqua: id == HslBandId.aqua ? value : aqua,
      blue: id == HslBandId.blue ? value : blue,
      purple: id == HslBandId.purple ? value : purple,
      magenta: id == HslBandId.magenta ? value : magenta,
    );
  }

  /// Soft weight for [hueDegrees] around [center] (±45° falloff).
  static double bandWeight(double hueDegrees, double center) {
    var delta = (hueDegrees - center).abs() % 360.0;
    if (delta > 180) delta = 360 - delta;
    if (delta >= 45) return 0.0;
    final t = 1.0 - (delta / 45.0);
    return t * t * (3 - 2 * t); // smoothstep
  }

  /// Applies selective HSL adjustments to an RGB triple in 0…1.
  (double, double, double) applyRgb(double r, double g, double b) {
    if (isIdentity) return (r, g, b);
    final hsl = rgbToHsl(r, g, b);
    var h = hsl.$1;
    var s = hsl.$2;
    var l = hsl.$3;

    for (final id in HslBandId.values) {
      final adj = band(id);
      if (adj.isIdentity) continue;
      final w = bandWeight(h * 360.0, id.centerDegrees);
      if (w <= 0) continue;
      h = (h + adj.hue * 0.5 * w) % 1.0;
      if (h < 0) h += 1.0;
      s = (s * (1.0 + adj.saturation * w)).clamp(0.0, 1.0);
      l = (l + adj.luminance * 0.35 * w).clamp(0.0, 1.0);
    }
    return hslToRgb(h, s, l);
  }

  /// Weighted average of band hue/sat for live ColorFilter approximation.
  (double hueApprox, double satApprox) previewApproximation() {
    if (isIdentity) return (0.0, 0.0);
    var hueSum = 0.0;
    var satSum = 0.0;
    var count = 0;
    for (final id in HslBandId.values) {
      final adj = band(id);
      if (adj.isIdentity) continue;
      hueSum += adj.hue;
      satSum += adj.saturation;
      count++;
    }
    if (count == 0) return (0.0, 0.0);
    return (
      (hueSum / count * 0.35).clamp(-1.0, 1.0),
      (satSum / count * 0.45).clamp(-1.0, 1.0),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HslBandsState &&
        other.red == red &&
        other.orange == orange &&
        other.yellow == yellow &&
        other.green == green &&
        other.aqua == aqua &&
        other.blue == blue &&
        other.purple == purple &&
        other.magenta == magenta;
  }

  @override
  int get hashCode => Object.hash(
        red,
        orange,
        yellow,
        green,
        aqua,
        blue,
        purple,
        magenta,
      );
}

/// RGB (0…1) → HSL (h 0…1, s 0…1, l 0…1).
(double, double, double) rgbToHsl(double r, double g, double b) {
  final maxC = math.max(r, math.max(g, b));
  final minC = math.min(r, math.min(g, b));
  final l = (maxC + minC) / 2;
  if ((maxC - minC).abs() < 1e-9) return (0.0, 0.0, l);
  final d = maxC - minC;
  final s = l > 0.5 ? d / (2 - maxC - minC) : d / (maxC + minC);
  double h;
  if (maxC == r) {
    h = ((g - b) / d + (g < b ? 6 : 0)) / 6;
  } else if (maxC == g) {
    h = ((b - r) / d + 2) / 6;
  } else {
    h = ((r - g) / d + 4) / 6;
  }
  return (h, s, l);
}

/// HSL (h 0…1, s 0…1, l 0…1) → RGB (0…1).
(double, double, double) hslToRgb(double h, double s, double l) {
  if (s <= 1e-9) return (l, l, l);
  double hue2rgb(double p, double q, double t) {
    var tt = t;
    if (tt < 0) tt += 1;
    if (tt > 1) tt -= 1;
    if (tt < 1 / 6) return p + (q - p) * 6 * tt;
    if (tt < 1 / 2) return q;
    if (tt < 2 / 3) return p + (q - p) * (2 / 3 - tt) * 6;
    return p;
  }

  final q = l < 0.5 ? l * (1 + s) : l + s - l * s;
  final p = 2 * l - q;
  return (
    hue2rgb(p, q, h + 1 / 3),
    hue2rgb(p, q, h),
    hue2rgb(p, q, h - 1 / 3),
  );
}

/// Generates a compact Adobe `.cube` LUT (size [size]) encoding [bands].
String generateHslBandsCubeText(HslBandsState bands, {int size = 17}) {
  final n = size.clamp(5, 33);
  final buf = StringBuffer()
    ..writeln('TITLE "ClipCraft HSL Bands"')
    ..writeln('LUT_3D_SIZE $n');
  for (var bi = 0; bi < n; bi++) {
    for (var gi = 0; gi < n; gi++) {
      for (var ri = 0; ri < n; ri++) {
        final r = ri / (n - 1);
        final g = gi / (n - 1);
        final b = bi / (n - 1);
        final out = bands.applyRgb(r, g, b);
        buf.writeln(
          '${out.$1.toStringAsFixed(6)} '
          '${out.$2.toStringAsFixed(6)} '
          '${out.$3.toStringAsFixed(6)}',
        );
      }
    }
  }
  return buf.toString();
}
