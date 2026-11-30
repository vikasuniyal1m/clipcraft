// One-tap "Auto Enhance": samples the photo's own pixels to estimate how
// dark/flat/dull it is, then suggests brightness/contrast/saturation
// adjustments (same -1..1 sliders the Filter tool already exposes) that
// push it toward a well-exposed, reasonably punchy default — no ML model,
// just basic image statistics, same spirit as a camera app's "Auto" button.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'analysis_downscale.dart';

class AutoEnhanceAdjustments {
  const AutoEnhanceAdjustments({
    required this.brightness,
    required this.contrast,
    required this.saturation,
  });

  /// All in the Filter tool's own -1..1 range.
  final double brightness;
  final double contrast;
  final double saturation;

  bool get isNoOp =>
      brightness.abs() < 0.02 && contrast.abs() < 0.02 && saturation.abs() < 0.02;
}

/// Samples up to ~20k pixels of [image] (striding through, not a full
/// decode-and-average over every pixel — plenty for a stable estimate,
/// much faster on large photos) to compute mean luminance, luminance
/// spread, and mean saturation, then maps each toward sensible targets.
Future<AutoEnhanceAdjustments> computeAutoEnhance(ui.Image image) async {
  // Sample from a downscaled copy: a 20k-pixel stride doesn't need full res,
  // and reading back the full image costs ~48MB on a 12MP photo.
  final analysis = await downscaleForAnalysis(image);
  final byteData = await analysis.toByteData(format: ui.ImageByteFormat.rawRgba);
  final pixelCount = analysis.width * analysis.height;
  if (!identical(analysis, image)) analysis.dispose();
  if (byteData == null) {
    return const AutoEnhanceAdjustments(
      brightness: 0,
      contrast: 0,
      saturation: 0,
    );
  }
  final bytes = byteData.buffer.asUint8List();
  if (pixelCount == 0) {
    return const AutoEnhanceAdjustments(
      brightness: 0,
      contrast: 0,
      saturation: 0,
    );
  }
  final step = math.max(1, pixelCount ~/ 20000);

  var sumLum = 0.0;
  var sumLumSq = 0.0;
  var sumSat = 0.0;
  var samples = 0;
  for (var i = 0; i < pixelCount; i += step) {
    final offset = i * 4;
    if (offset + 2 >= bytes.length) break;
    final r = bytes[offset] / 255.0;
    final g = bytes[offset + 1] / 255.0;
    final b = bytes[offset + 2] / 255.0;
    final lum = 0.299 * r + 0.587 * g + 0.114 * b;
    sumLum += lum;
    sumLumSq += lum * lum;
    final maxC = math.max(r, math.max(g, b));
    final minC = math.min(r, math.min(g, b));
    sumSat += maxC - minC;
    samples++;
  }
  if (samples == 0) {
    return const AutoEnhanceAdjustments(
      brightness: 0,
      contrast: 0,
      saturation: 0,
    );
  }

  final meanLum = sumLum / samples;
  final variance = math.max(0.0, sumLumSq / samples - meanLum * meanLum);
  final stdLum = math.sqrt(variance);
  final meanSat = sumSat / samples;

  // Push mean luminance toward a comfortable mid-tone (0.5), spread
  // (contrast) toward a reasonably punchy ~0.22 stddev, and saturation
  // toward a moderately vivid ~0.28 mean — all damped (<1) so a photo
  // that's already close to these targets gets left mostly alone instead
  // of always being nudged by the same fixed amount.
  final brightness = ((0.5 - meanLum) * 0.6).clamp(-0.3, 0.3);
  final contrast = ((0.22 - stdLum) * 1.2).clamp(-0.1, 0.3);
  final saturation = ((0.28 - meanSat) * 0.8).clamp(-0.1, 0.25);

  return AutoEnhanceAdjustments(
    brightness: brightness,
    contrast: contrast,
    saturation: saturation,
  );
}
