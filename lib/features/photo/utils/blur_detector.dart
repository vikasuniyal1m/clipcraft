// "Check Sharpness": estimates how blurry a photo is via a classic
// Laplacian-variance heuristic — no ML model, same spirit as Auto Enhance
// (plain pixel statistics). A sharp, in-focus photo has lots of strong
// edges, so the 2nd-derivative (Laplacian) response varies a lot across
// the image; a blurry photo's edges are soft, so that response stays low
// and flat almost everywhere.
//
// Note: true duplicate-photo detection needs a multi-photo gallery to
// compare against, which this single-photo-session editor doesn't have —
// this covers the "blurry" half of that Small-tier idea, not duplicates.

import 'dart:ui' as ui;

import 'analysis_downscale.dart';

class BlurCheckResult {
  const BlurCheckResult({required this.isBlurry, required this.sharpnessScore});

  /// True when [sharpnessScore] falls below the blur threshold.
  final bool isBlurry;

  /// Raw Laplacian-response variance — higher means sharper. Exposed
  /// mainly for debugging/tuning; the bool is what callers should act on.
  final double sharpnessScore;
}

/// Below this Laplacian-variance value (on a 0..1 luminance scale), a
/// photo is flagged as blurry. Picked empirically against a handful of
/// obviously-sharp vs. obviously-blurry test photos — not a calibrated
/// camera-grade threshold, so it may need retuning against real user
/// photos if it proves too trigger-happy or too lax.
const double kBlurThreshold = 0.0008;

/// Downsamples [image] to a [gridSize]x[gridSize] luminance grid (cheap,
/// resolution-independent) and computes the variance of its Laplacian
/// (4-neighbor second-derivative) response.
Future<BlurCheckResult> computeBlurCheck(
  ui.Image image, {
  int gridSize = 120,
  double threshold = kBlurThreshold,
}) async {
  // Read back a downscaled copy: the grid sample below doesn't need full res.
  final analysis = await downscaleForAnalysis(image);
  final byteData = await analysis.toByteData(format: ui.ImageByteFormat.rawRgba);
  final w = analysis.width;
  final h = analysis.height;
  if (!identical(analysis, image)) analysis.dispose();
  if (byteData == null) {
    return const BlurCheckResult(isBlurry: false, sharpnessScore: 1);
  }
  final bytes = byteData.buffer.asUint8List();
  if (w == 0 || h == 0) {
    return const BlurCheckResult(isBlurry: false, sharpnessScore: 1);
  }

  final lum = List<double>.filled(gridSize * gridSize, 0);
  for (var gy = 0; gy < gridSize; gy++) {
    final sy = (gy * h / gridSize).floor().clamp(0, h - 1);
    for (var gx = 0; gx < gridSize; gx++) {
      final sx = (gx * w / gridSize).floor().clamp(0, w - 1);
      final offset = (sy * w + sx) * 4;
      if (offset + 2 >= bytes.length) continue;
      final r = bytes[offset] / 255.0;
      final g = bytes[offset + 1] / 255.0;
      final b = bytes[offset + 2] / 255.0;
      lum[gy * gridSize + gx] = 0.299 * r + 0.587 * g + 0.114 * b;
    }
  }

  var sum = 0.0;
  var sumSq = 0.0;
  var count = 0;
  for (var gy = 1; gy < gridSize - 1; gy++) {
    for (var gx = 1; gx < gridSize - 1; gx++) {
      final i = gy * gridSize + gx;
      final laplacian =
          4 * lum[i] - lum[i - 1] - lum[i + 1] - lum[i - gridSize] - lum[i + gridSize];
      sum += laplacian;
      sumSq += laplacian * laplacian;
      count++;
    }
  }
  if (count == 0) {
    return const BlurCheckResult(isBlurry: false, sharpnessScore: 1);
  }

  final mean = sum / count;
  final variance = (sumSq / count) - (mean * mean);
  return BlurCheckResult(
    isBlurry: variance < threshold,
    sharpnessScore: variance,
  );
}
