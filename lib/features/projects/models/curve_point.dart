// A single control point on a tone curve, normalized 0..1 on both axes
// (x = input tone, y = output tone; y=x is the identity/no-op line).

/// One draggable point on the curves editor graph.
class CurvePoint {
  const CurvePoint(this.x, this.y);

  final double x;
  final double y;

  CurvePoint clamped() => CurvePoint(x.clamp(0.0, 1.0), y.clamp(0.0, 1.0));

  @override
  bool operator ==(Object other) =>
      other is CurvePoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'CurvePoint($x, $y)';
}

/// Identity curve (straight diagonal — no tonal change).
const kIdentityCurve = <CurvePoint>[CurvePoint(0, 0), CurvePoint(1, 1)];

/// True when [points] is the identity line (no-op curve).
bool isIdentityCurve(List<CurvePoint> points) {
  if (points.length != 2) return false;
  return points[0] == kIdentityCurve[0] && points[1] == kIdentityCurve[1];
}

/// Parses curve points from saved JSON (`[[x,y], [x,y], ...]`), falling back
/// to the identity line when missing/invalid.
List<CurvePoint> curvePointsFromJson(Object? json) {
  if (json is! List) return kIdentityCurve;
  final points = <CurvePoint>[];
  for (final entry in json) {
    if (entry is List && entry.length == 2) {
      final x = (entry[0] as num?)?.toDouble();
      final y = (entry[1] as num?)?.toDouble();
      if (x != null && y != null) {
        points.add(CurvePoint(x, y).clamped());
      }
    }
  }
  points.sort((a, b) => a.x.compareTo(b.x));
  if (points.length < 2) return kIdentityCurve;
  return points;
}

/// Serializes curve points to JSON (`[[x,y], [x,y], ...]`).
List<List<double>> curvePointsToJson(List<CurvePoint> points) =>
    [for (final p in points) [p.x, p.y]];

/// Linear interpolation through [points] (already sorted by x) at [x].
double evaluateCurveAt(List<CurvePoint> points, double x) {
  if (points.isEmpty) return x;
  if (x <= points.first.x) return points.first.y;
  if (x >= points.last.x) return points.last.y;
  for (var i = 0; i < points.length - 1; i++) {
    final a = points[i];
    final b = points[i + 1];
    if (x >= a.x && x <= b.x) {
      final span = b.x - a.x;
      if (span <= 0) return a.y;
      final t = (x - a.x) / span;
      return a.y + (b.y - a.y) * t;
    }
  }
  return x;
}
