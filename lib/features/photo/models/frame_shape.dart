// Frame shapes — clips the photo into a mask shape (InShot-style "Frame"
// tool). Each shape builds a [Path] inside a given square bounds rect;
// polygon shapes share one vertex-angle generator, a few need bespoke math
// (circle, rounded square, heart).

import 'dart:math' as math;
import 'dart:ui';

enum FrameShapeId {
  none,
  square,
  circle,
  roundedSquare,
  heart,
  diamond,
  star,
  triangle,
  hexagon,
  invertedTriangle,
  rectangle,
  verticalRectangle,
  pentagon,
  multiStar,
}

class FrameShapeDef {
  const FrameShapeDef(this.id, this.label);

  final FrameShapeId id;
  final String label;
}

const kFrameShapes = <FrameShapeDef>[
  FrameShapeDef(FrameShapeId.none, 'None'),
  FrameShapeDef(FrameShapeId.square, 'Square'),
  FrameShapeDef(FrameShapeId.circle, 'Circle'),
  FrameShapeDef(FrameShapeId.roundedSquare, 'Round Sq'),
  FrameShapeDef(FrameShapeId.heart, 'Heart'),
  FrameShapeDef(FrameShapeId.diamond, 'Diamond'),
  FrameShapeDef(FrameShapeId.star, 'Star'),
  FrameShapeDef(FrameShapeId.triangle, 'Triangle'),
  FrameShapeDef(FrameShapeId.hexagon, 'Hexagon'),
  FrameShapeDef(FrameShapeId.invertedTriangle, 'Inv. Triangle'),
  FrameShapeDef(FrameShapeId.rectangle, 'Rectangle'),
  FrameShapeDef(FrameShapeId.verticalRectangle, 'V. Rectangle'),
  FrameShapeDef(FrameShapeId.pentagon, 'Pentagon'),
  FrameShapeDef(FrameShapeId.multiStar, 'Multi Star'),
];

FrameShapeDef frameShapeById(FrameShapeId id) => kFrameShapes.firstWhere(
  (s) => s.id == id,
  orElse: () => kFrameShapes.first,
);

/// Builds the clip [Path] for [id] centered within [bounds].
Path buildFrameShapePath(FrameShapeId id, Rect bounds) {
  final cx = bounds.center.dx;
  final cy = bounds.center.dy;
  final rx = bounds.width / 2;
  final ry = bounds.height / 2;

  switch (id) {
    case FrameShapeId.none:
    case FrameShapeId.square:
    case FrameShapeId.rectangle:
      return Path()..addRect(bounds);
    case FrameShapeId.verticalRectangle:
      final narrow = Rect.fromCenter(
        center: bounds.center,
        width: bounds.width * 0.66,
        height: bounds.height,
      );
      return Path()..addRect(narrow);
    case FrameShapeId.circle:
      return Path()..addOval(bounds);
    case FrameShapeId.roundedSquare:
      return Path()..addRRect(
        RRect.fromRectAndRadius(
          bounds,
          Radius.circular(bounds.shortestSide * 0.18),
        ),
      );
    case FrameShapeId.heart:
      return _heartPath(bounds);
    case FrameShapeId.diamond:
      return _polygonPath(cx, cy, rx, ry, 4, rotationDeg: 45);
    case FrameShapeId.triangle:
      return _polygonPath(cx, cy, rx, ry, 3, rotationDeg: -90);
    case FrameShapeId.invertedTriangle:
      return _polygonPath(cx, cy, rx, ry, 3, rotationDeg: 90);
    case FrameShapeId.hexagon:
      return _polygonPath(cx, cy, rx, ry, 6, rotationDeg: -90);
    case FrameShapeId.pentagon:
      return _polygonPath(cx, cy, rx, ry, 5, rotationDeg: -90);
    case FrameShapeId.star:
      return _starPath(cx, cy, rx, ry, 5);
    case FrameShapeId.multiStar:
      return _starPath(cx, cy, rx, ry, 8);
  }
}

Path _polygonPath(
  double cx,
  double cy,
  double rx,
  double ry,
  int sides, {
  double rotationDeg = 0,
}) {
  final path = Path();
  final rotation = rotationDeg * math.pi / 180;
  for (var i = 0; i < sides; i++) {
    final angle = rotation + (2 * math.pi * i / sides);
    final x = cx + rx * math.cos(angle);
    final y = cy + ry * math.sin(angle);
    if (i == 0) {
      path.moveTo(x, y);
    } else {
      path.lineTo(x, y);
    }
  }
  path.close();
  return path;
}

Path _starPath(double cx, double cy, double rx, double ry, int points) {
  final path = Path();
  const rotation = -math.pi / 2;
  const innerFactor = 0.45;
  for (var i = 0; i < points * 2; i++) {
    final angle = rotation + (math.pi * i / points);
    final r = i.isEven ? 1.0 : innerFactor;
    final x = cx + rx * r * math.cos(angle);
    final y = cy + ry * r * math.sin(angle);
    if (i == 0) {
      path.moveTo(x, y);
    } else {
      path.lineTo(x, y);
    }
  }
  path.close();
  return path;
}

Path _heartPath(Rect bounds) {
  final w = bounds.width;
  final h = bounds.height;
  final left = bounds.left;
  final top = bounds.top;
  final path = Path()
    ..moveTo(left + w * 0.5, top + h * 0.92)
    ..cubicTo(
      left - w * 0.1,
      top + h * 0.55,
      left + w * 0.05,
      top + h * 0.05,
      left + w * 0.5,
      top + h * 0.28,
    )
    ..cubicTo(
      left + w * 0.95,
      top + h * 0.05,
      left + w * 1.1,
      top + h * 0.55,
      left + w * 0.5,
      top + h * 0.92,
    )
    ..close();
  return path;
}
