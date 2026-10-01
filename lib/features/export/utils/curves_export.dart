// Bakes a [ClipFilterState.curvePoints] tone curve into FFmpeg's native
// `curves` filter — pixel-accurate (unlike the preview's linear-matrix
// approximation in `ClipFilterState.toPreviewLook`).

import '../../projects/models/curve_point.dart';

/// Builds the `curves=master='x1/y1 x2/y2 ...'` fragment for [points], or
/// null when [points] is the identity line (nothing to bake).
String? ffmpegCurvesFilter(List<CurvePoint> points) {
  if (isIdentityCurve(points)) return null;

  final sorted = [...points]..sort((a, b) => a.x.compareTo(b.x));
  // FFmpeg's curves filter requires strictly increasing x — drop points
  // that collide after clamping/sorting.
  final deduped = <CurvePoint>[];
  for (final p in sorted) {
    final c = p.clamped();
    if (deduped.isNotEmpty && c.x <= deduped.last.x) continue;
    deduped.add(c);
  }
  if (deduped.length < 2) return null;

  final pairs = deduped
      .map((p) => '${_fmt(p.x)}/${_fmt(p.y)}')
      .join(' ');
  return "curves=master='$pairs'";
}

String _fmt(double v) => v.toStringAsFixed(4);
