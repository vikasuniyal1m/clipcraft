// Bakes Flutter [ColorFilter.matrix] grades into an FFmpeg `-vf` fragment.

import 'dart:io';

import 'pve_color_filter_mapper.dart';

/// Builds an FFmpeg `geq` filter that applies the same 4×5 matrix as Flutter
/// [ColorFilter.matrix] / [PreviewLook.colorMatrix] (RGB, 0–255 bias column).
///
/// Returns `null` when [matrix] is identity (no-op).
String? buildFfmpegColorMatrixFilter(List<double> matrix) {
  if (matrix.length != 20 || isIdentityColorMatrix(matrix)) {
    return null;
  }

  String coeff(double v) => v.toStringAsFixed(6);

  // Flutter: R' = m0*R + m1*G + m2*B + m3*A + m4  (A≈255; our grades use m3=0)
  final r = 'clip(${coeff(matrix[0])}*r(X,Y)+${coeff(matrix[1])}*g(X,Y)+'
      '${coeff(matrix[2])}*b(X,Y)+${coeff(matrix[4])},0,255)';
  final g = 'clip(${coeff(matrix[5])}*r(X,Y)+${coeff(matrix[6])}*g(X,Y)+'
      '${coeff(matrix[7])}*b(X,Y)+${coeff(matrix[9])},0,255)';
  final b = 'clip(${coeff(matrix[10])}*r(X,Y)+${coeff(matrix[11])}*g(X,Y)+'
      '${coeff(matrix[12])}*b(X,Y)+${coeff(matrix[14])},0,255)';

  // gbrp → geq (RGB) → yuv420p for h264.
  return "format=gbrp,geq=r='$r':g='$g':b='$b',format=yuv420p";
}

/// Appends a color-matrix bake to an existing `-vf` chain when needed.
String appendFfmpegColorMatrixFilter(
  String videoFilter,
  List<double> matrix,
) {
  final fragment = buildFfmpegColorMatrixFilter(matrix);
  if (fragment == null) return videoFilter;
  if (videoFilter.isEmpty) return fragment;
  return '$videoFilter,$fragment';
}

/// Appends FFmpeg `lut3d` when a `.cube` path exists (escaped for `-vf`).
///
/// Missing files are skipped so a stale `lutPath` cannot fail the whole export.
String appendFfmpegLut3dFilter(String videoFilter, String? lutPath) {
  final path = lutPath?.trim();
  if (path == null || path.isEmpty) return videoFilter;
  if (!File(path).existsSync()) return videoFilter;
  // Escape characters that break filtergraph parsing.
  final escaped = path
      .replaceAll(r'\', r'\\')
      .replaceAll(':', r'\:')
      .replaceAll("'", r"\'")
      .replaceAll('[', r'\[')
      .replaceAll(']', r'\]')
      .replaceAll(',', r'\,');
  final fragment = "lut3d='$escaped'";
  if (videoFilter.isEmpty) return fragment;
  return '$videoFilter,$fragment';
}
