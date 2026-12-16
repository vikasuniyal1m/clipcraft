// Shape mask applied to a main / B-roll video clip (InShot-style).

import 'dart:math' as math;
import 'dart:ui';

/// Named clip mask shapes stored on [VideoClip.maskShape].
enum ClipMaskShape {
  none,
  linear,
  doubleLinear,
  rect,
  circle,
  oval,
  heart,
  star,
}

/// Parses a saved mask name; unknown values become [ClipMaskShape.none].
ClipMaskShape parseClipMaskShape(String? value) {
  if (value == null || value.isEmpty) return ClipMaskShape.none;
  for (final shape in ClipMaskShape.values) {
    if (shape.name == value) return shape;
  }
  // Legacy / audit aliases.
  if (value == 'double') return ClipMaskShape.doubleLinear;
  return ClipMaskShape.none;
}

extension ClipMaskShapeX on ClipMaskShape {
  String get label => switch (this) {
        ClipMaskShape.none => 'None',
        ClipMaskShape.linear => 'Linear',
        ClipMaskShape.doubleLinear => 'Double',
        ClipMaskShape.rect => 'Rect',
        ClipMaskShape.circle => 'Circle',
        ClipMaskShape.oval => 'Oval',
        ClipMaskShape.heart => 'Heart',
        ClipMaskShape.star => 'Star',
      };

  bool get isActive => this != ClipMaskShape.none;
}

/// Builds a clip path for [shape] inside [bounds] (preview).
Path clipMaskPath(ClipMaskShape shape, Rect bounds) {
  final center = bounds.center;
  final w = bounds.width;
  final h = bounds.height;
  switch (shape) {
    case ClipMaskShape.none:
      return Path()..addRect(bounds);
    case ClipMaskShape.rect:
      return Path()
        ..addRRect(
          RRect.fromRectAndRadius(bounds.deflate(w * 0.04), Radius.circular(w * 0.04)),
        );
    case ClipMaskShape.circle:
      final r = math.min(w, h) * 0.48;
      return Path()..addOval(Rect.fromCircle(center: center, radius: r));
    case ClipMaskShape.oval:
      return Path()
        ..addOval(
          Rect.fromCenter(
            center: center,
            width: w * 0.86,
            height: h * 0.72,
          ),
        );
    case ClipMaskShape.linear:
      // Soft left→right reveal — approximate with a tall rounded diamond strip.
      return Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, 0, w * 0.55, h),
            Radius.circular(w * 0.08),
          ),
        );
    case ClipMaskShape.doubleLinear:
      final path = Path();
      path.addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, w * 0.38, h),
          Radius.circular(w * 0.06),
        ),
      );
      path.addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(w * 0.62, 0, w * 0.38, h),
          Radius.circular(w * 0.06),
        ),
      );
      return path;
    case ClipMaskShape.heart:
      return _heartPath(center, math.min(w, h) * 0.46);
    case ClipMaskShape.star:
      return _starPath(center, math.min(w, h) * 0.46, points: 5);
  }
}

Path _heartPath(Offset center, double size) {
  final path = Path();
  final top = center.dy - size * 0.35;
  path.moveTo(center.dx, top + size * 0.35);
  path.cubicTo(
    center.dx - size * 0.15,
    top,
    center.dx - size,
    top + size * 0.1,
    center.dx - size,
    top + size * 0.55,
  );
  path.cubicTo(
    center.dx - size,
    top + size * 1.05,
    center.dx,
    top + size * 1.25,
    center.dx,
    top + size * 1.45,
  );
  path.cubicTo(
    center.dx,
    top + size * 1.25,
    center.dx + size,
    top + size * 1.05,
    center.dx + size,
    top + size * 0.55,
  );
  path.cubicTo(
    center.dx + size,
    top + size * 0.1,
    center.dx + size * 0.15,
    top,
    center.dx,
    top + size * 0.35,
  );
  path.close();
  return path;
}

Path _starPath(Offset center, double radius, {int points = 5}) {
  final path = Path();
  final inner = radius * 0.42;
  for (var i = 0; i < points * 2; i++) {
    final r = i.isEven ? radius : inner;
    final angle = -math.pi / 2 + (i * math.pi / points);
    final x = center.dx + r * math.cos(angle);
    final y = center.dy + r * math.sin(angle);
    if (i == 0) {
      path.moveTo(x, y);
    } else {
      path.lineTo(x, y);
    }
  }
  path.close();
  return path;
}
