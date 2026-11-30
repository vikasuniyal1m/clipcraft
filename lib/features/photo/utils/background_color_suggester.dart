// Suggests a canvas background color that complements a selfie-cutout
// subject — samples the cutout's own (opaque) pixels for a dominant
// color, then picks a background a fixed hue-rotation + lightness shift
// away so it contrasts instead of blending in. Pure pixel statistics, no
// ML model.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart' show HSLColor, Color;

/// Samples [cutoutImagePath] and returns the average opaque subject color.
/// Returns null if the image has no opaque pixels to sample.
Future<Color?> _averageSubjectColor(String cutoutImagePath) async {
  final bytes = await File(cutoutImagePath).readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final byteData = await frame.image.toByteData(
    format: ui.ImageByteFormat.rawRgba,
  );
  frame.image.dispose();
  if (byteData == null) return null;

  final pixels = byteData.buffer.asUint8List();
  final pixelCount = pixels.length ~/ 4;
  final step = pixelCount > 20000 ? pixelCount ~/ 20000 : 1;

  var sumR = 0.0;
  var sumG = 0.0;
  var sumB = 0.0;
  var count = 0;
  for (var i = 0; i < pixelCount; i += step) {
    final o = i * 4;
    final alpha = pixels[o + 3];
    if (alpha < 128) continue;
    sumR += pixels[o];
    sumG += pixels[o + 1];
    sumB += pixels[o + 2];
    count++;
  }
  if (count == 0) return null;

  return Color.fromARGB(
    255,
    (sumR / count).round(),
    (sumG / count).round(),
    (sumB / count).round(),
  );
}

/// Suggests a palette-matched gradient preset for a cutout subject using the
/// subject's dominant hue, then falls back to a complementary plain color.
Future<String?> suggestBackgroundPreset(String cutoutImagePath) async {
  final subjectColor = await _averageSubjectColor(cutoutImagePath);
  if (subjectColor == null) return null;

  final hsl = HSLColor.fromColor(subjectColor);
  final hue = hsl.hue;
  final isLight = hsl.lightness > 0.68;
  final isWarm = hue < 60 || hue > 330;
  final isCool = hue > 150 && hue < 260;

  if (isWarm) {
    return isLight ? 'grad_candy' : 'grad_fire';
  }
  if (isCool) {
    return isLight ? 'aes_sky' : 'grad_ocean';
  }
  if (hue > 70 && hue < 150) {
    return isLight ? 'aes_mint' : 'grad_forest';
  }
  if (hue > 260 && hue < 320) {
    return isLight ? 'aes_lavender' : 'grad_royal';
  }
  return isLight ? 'aes_cream' : 'grad_mono';
}

/// Samples [cutoutImagePath] (a selfie-cutout PNG with a transparent
/// background) for its subject's dominant color and returns a
/// complementary ARGB background color. Returns null if the image has no
/// opaque pixels to sample (shouldn't happen for a real cutout).
Future<int?> suggestComplementaryBackground(String cutoutImagePath) async {
  final subjectColor = await _averageSubjectColor(cutoutImagePath);
  if (subjectColor == null) return null;

  final hsl = HSLColor.fromColor(subjectColor);
  final complementary = hsl
      .withHue((hsl.hue + 180) % 360)
      .withSaturation((hsl.saturation * 0.5).clamp(0.0, 1.0))
      .withLightness(0.82);

  return complementary.toColor().toARGB32();
}
