/// Canvas alignment snap for freestyle collage items (normalized 0..1).

class SnapResult {
  const SnapResult({
    required this.cx,
    required this.cy,
    this.showVertical = false,
    this.showHorizontal = false,
  });

  final double cx;
  final double cy;
  final bool showVertical;
  final bool showHorizontal;
}

abstract final class AlignmentSnap {
  /// Snap threshold in normalized canvas units (~2.5% of width/height).
  static const threshold = 0.025;

  static const guides = <double>[0.0, 0.5, 1.0];

  static SnapResult snap(double cx, double cy) {
    var outX = cx;
    var outY = cy;
    var v = false;
    var h = false;
    for (final g in guides) {
      if ((cx - g).abs() <= threshold) {
        outX = g;
        v = true;
      }
      if ((cy - g).abs() <= threshold) {
        outY = g;
        h = true;
      }
    }
    return SnapResult(
      cx: outX,
      cy: outY,
      showVertical: v,
      showHorizontal: h,
    );
  }
}
