// Shared photo-rendering math + drawing, used identically by the live
// preview (CustomPainter) and the PNG exporter — same [ui.Canvas] type in
// both (Flutter's painting `Canvas` IS `dart:ui.Canvas`), so this is the
// single source of truth for crop/rotate/canvas/frame/effect/doodle
// rendering. Keeping it in one place is what guarantees "what you see is
// what you export".

import 'dart:math' as math;
import 'dart:ui' as ui;

import '../../collage/utils/collage_exporter.dart' show coverFitSrcRect;
import '../models/background_fill.dart';
import '../models/doodle_stroke.dart';
import '../models/effect_catalog.dart';
import '../models/frame_shape.dart';
import '../models/photo_project.dart';

/// Pre-computed geometry for one photo render pass.
class PhotoLayout {
  const PhotoLayout({
    required this.cropRect,
    required this.canvasWidth,
    required this.canvasHeight,
    required this.destWidth,
    required this.destHeight,
  });

  /// Crop sub-rect of the SOURCE image, in source pixel coordinates.
  final ui.Rect cropRect;

  final double canvasWidth;
  final double canvasHeight;

  /// Size of the rotated content as actually drawn (post contain-fit when
  /// a canvas ratio is set; otherwise equals the rotated crop size).
  final double destWidth;
  final double destHeight;
}

/// Computes crop/rotate/canvas geometry — pure, no image decoding.
///
/// [previewFullForCropBox] shows the whole image regardless of
/// [PhotoProject.cropBox] — used while the Crop tool's drag-box editor is
/// open, since that UI draws its own box overlay on top of the full photo
/// rather than showing the already-cropped result.
PhotoLayout computePhotoLayout(
  PhotoProject project,
  double srcW,
  double srcH, {
  bool previewFullForCropBox = false,
}) {
  final ui.Rect cropRect;
  if (project.cropRatio == null) {
    // Free crop: a manually-dragged box (InShot-style handles) takes the
    // source rect directly — no ratio to cover-fit against.
    final box = previewFullForCropBox ? PhotoCropBox.full : project.cropBox;
    cropRect = ui.Rect.fromLTRB(
      box.left * srcW,
      box.top * srcH,
      box.right * srcW,
      box.bottom * srcH,
    );
  } else {
    // Fixed ratio: cover-fit, with manual pinch-zoom/pan
    // (cropImageTransform) letting the user pick which part of that
    // ratio-shaped window to keep.
    final transform = project.cropImageTransform;
    cropRect = coverFitSrcRect(
      imageWidth: srcW,
      imageHeight: srcH,
      destAspect: project.cropRatio!,
      zoom: transform.scale,
      panX: transform.panX,
      panY: transform.panY,
    );
  }

  final odd = project.rotationQuarterTurns.isOdd;
  final drawW = odd ? cropRect.height : cropRect.width;
  final drawH = odd ? cropRect.width : cropRect.height;

  double canvasW;
  double canvasH;
  double destW;
  double destH;
  if (project.canvasRatio == null) {
    canvasW = drawW;
    canvasH = drawH;
    destW = drawW;
    destH = drawH;
  } else {
    final longSide = math.max(drawW, drawH);
    if (project.canvasRatio! >= 1) {
      canvasW = longSide;
      canvasH = longSide / project.canvasRatio!;
    } else {
      canvasH = longSide;
      canvasW = longSide * project.canvasRatio!;
    }
    final scale = math.min(canvasW / drawW, canvasH / drawH);
    destW = drawW * scale;
    destH = drawH * scale;
  }

  // Shrinks the drawn content uniformly so a [Background] fill (color,
  // blur, gradient, pattern, texture) is visible as a border all around —
  // otherwise, when the canvas ratio matches the photo's own aspect, the
  // photo covers 100% of the canvas and no background would ever show.
  if (project.canvasPadding > 0) {
    final shrink = 1 - project.canvasPadding;
    destW *= shrink;
    destH *= shrink;
  }

  return PhotoLayout(
    cropRect: cropRect,
    canvasWidth: canvasW,
    canvasHeight: canvasH,
    destWidth: destW,
    destHeight: destH,
  );
}

/// Maps canvas-normalized strokes (0..1 over the preview) onto source-image
/// UVs, undoing the same crop / rotate / flip / letterbox [paintPhotoBase] uses.
///
/// Needed for Magic Erase: the brush is painted in canvas space, but the healer
/// stamps onto the raw [PhotoProject.renderImagePath] bitmap.
List<DoodleStroke> mapCanvasStrokesToSourceImage({
  required List<DoodleStroke> strokes,
  required PhotoProject project,
  required PhotoLayout layout,
  required double imageWidth,
  required double imageHeight,
}) {
  if (strokes.isEmpty || imageWidth <= 0 || imageHeight <= 0) return strokes;

  final w = layout.canvasWidth;
  final h = layout.canvasHeight;
  if (w <= 0 || h <= 0) return strokes;

  final odd = project.rotationQuarterTurns.isOdd;
  final cropW = odd ? layout.cropRect.height : layout.cropRect.width;
  final cropH = odd ? layout.cropRect.width : layout.cropRect.height;
  if (cropW <= 0 || cropH <= 0) return strokes;
  final contentScaleW = layout.destWidth / cropW;
  final contentScaleH = layout.destHeight / cropH;
  final localW = layout.cropRect.width * contentScaleW;
  final localH = layout.cropRect.height * contentScaleH;
  if (localW <= 0 || localH <= 0) return strokes;

  final turns = project.rotationQuarterTurns % 4;

  DoodlePoint mapPoint(DoodlePoint p) {
    // Canvas UV → centered canvas pixels (same space as paintPhotoBase).
    var x = p.x * w - w / 2;
    var y = p.y * h - h / 2;

    // Inverse of: rotate then flipH.
    if (project.flipH) x = -x;
    for (var i = 0; i < turns; i++) {
      // Inverse of +90° CW with y-down: (x, y) → (y, -x)
      final t = x;
      x = y;
      y = -t;
    }

    final u = ((x / localW) + 0.5).clamp(0.0, 1.0);
    final v = ((y / localH) + 0.5).clamp(0.0, 1.0);
    final imgX = layout.cropRect.left + u * layout.cropRect.width;
    final imgY = layout.cropRect.top + v * layout.cropRect.height;
    return DoodlePoint(
      (imgX / imageWidth).clamp(0.0, 1.0),
      (imgY / imageHeight).clamp(0.0, 1.0),
    );
  }

  return [
    for (final stroke in strokes)
      DoodleStroke(
        points: [for (final pt in stroke.points) mapPoint(pt)],
        colorArgb: stroke.colorArgb,
        strokeWidth: stroke.strokeWidth,
        isEraser: stroke.isEraser,
      ),
  ];
}

const _kRedOnlyMatrix = <double>[
  1, 0, 0, 0, 0, //
  0, 0, 0, 0, 0, //
  0, 0, 0, 0, 0, //
  0, 0, 0, 1, 0, //
];

const _kCyanOnlyMatrix = <double>[
  0, 0, 0, 0, 0, //
  0, 1, 0, 0, 0, //
  0, 0, 1, 0, 0, //
  0, 0, 0, 1, 0, //
];

/// Draws the base image (crop/rotate/flip/filter baked in) plus any effect
/// that needs to re-sample the image itself (RGB-split/ghost/split-mirror),
/// the frame border, the procedural effect overlay, and doodle strokes —
/// everything EXCEPT text/sticker layers (those stay in the caller's own
/// rasterized-overlay pipeline, since they're async).
void paintPhotoBase({
  required ui.Canvas canvas,
  required ui.Image image,
  required PhotoProject project,
  required PhotoLayout layout,
  required ui.Paint filterPaint,
  ui.Image? customBackground,
}) {
  final w = layout.canvasWidth;
  final h = layout.canvasHeight;
  final canvasRect = ui.Rect.fromLTWH(0, 0, w, h);
  final minSide = math.min(w, h);

  if (customBackground != null) {
    paintCustomBackgroundImage(
      canvas: canvas,
      rect: canvasRect,
      bg: customBackground,
    );
  } else {
    _paintBackgroundFill(
      canvas: canvas,
      rect: canvasRect,
      project: project,
      image: image,
    );
  }

  if (project.frameShapeId != FrameShapeId.none) {
    _paintShapeFrame(
      canvas: canvas,
      image: image,
      project: project,
      canvasRect: canvasRect,
      filterPaint: filterPaint,
    );
    _paintEffectOverlay(
      canvas: canvas,
      rect: canvasRect,
      effect: effectById(project.effectId),
      intensity: project.effectIntensity,
    );
    _paintDoodle(canvas, ui.Size(w, h), project.doodleStrokes);
    return;
  }

  final odd = project.rotationQuarterTurns.isOdd;
  final cropW = odd ? layout.cropRect.height : layout.cropRect.width;
  final cropH = odd ? layout.cropRect.width : layout.cropRect.height;
  final contentScaleW = layout.destWidth / cropW;
  final contentScaleH = layout.destHeight / cropH;
  final localW = layout.cropRect.width * contentScaleW;
  final localH = layout.cropRect.height * contentScaleH;

  void drawBaseOnce(
    ui.Canvas c, {
    double dx = 0,
    double dy = 0,
    ui.Paint? paint,
  }) {
    c.save();
    c.translate(w / 2 + dx, h / 2 + dy);
    if (project.rotationQuarterTurns != 0) {
      c.rotate(project.rotationQuarterTurns * math.pi / 2);
    }
    c.scale(project.flipH ? -1.0 : 1.0, 1.0);
    c.drawImageRect(
      image,
      layout.cropRect,
      ui.Rect.fromCenter(center: ui.Offset.zero, width: localW, height: localH),
      paint ?? filterPaint,
    );
    c.restore();
  }

  final effect = effectById(project.effectId);
  final intensity = project.effectIntensity;

  switch (effect?.kind) {
    case EffectKind.rgbSplit:
      drawBaseOnce(canvas);
      final offset = minSide * 0.012 * intensity * effect!.paramA;
      canvas.saveLayer(canvasRect, ui.Paint());
      drawBaseOnce(
        canvas,
        dx: -offset,
        paint: ui.Paint()
          ..colorFilter = const ui.ColorFilter.matrix(_kRedOnlyMatrix)
          ..blendMode = ui.BlendMode.screen,
      );
      drawBaseOnce(
        canvas,
        dx: offset,
        paint: ui.Paint()
          ..colorFilter = const ui.ColorFilter.matrix(_kCyanOnlyMatrix)
          ..blendMode = ui.BlendMode.screen,
      );
      canvas.restore();
    case EffectKind.ghost:
      drawBaseOnce(canvas);
      final offset = minSide * 0.02 * intensity * effect!.paramA;
      final opacity = (0.4 * intensity).clamp(0.0, 1.0);
      drawBaseOnce(
        canvas,
        dx: offset,
        dy: offset * 0.6,
        paint: ui.Paint()
          ..colorFilter = ui.ColorFilter.matrix([
            1, 0, 0, 0, 0, //
            0, 1, 0, 0, 0, //
            0, 0, 1, 0, 0, //
            0, 0, 0, opacity, 0, //
          ])
          ..blendMode = ui.BlendMode.screen,
      );
    case EffectKind.splitMirror:
      drawBaseOnce(canvas);
      final frac = (0.5 * (effect!.paramA)).clamp(0.2, 0.85);
      final mirrorRect = ui.Rect.fromLTWH(w * (1 - frac), 0, w * frac, h);
      canvas.save();
      canvas.clipRect(mirrorRect);
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
      drawBaseOnce(canvas, dx: -w / 2, dy: 0, paint: filterPaint);
      canvas.restore();
    default:
      drawBaseOnce(canvas);
  }

  if (project.frameColor != null && project.frameWidth > 0) {
    canvas.drawRect(
      canvasRect.deflate(project.frameWidth / 2),
      ui.Paint()
        ..color = ui.Color(project.frameColor!)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = project.frameWidth,
    );
  }

  _paintEffectOverlay(
    canvas: canvas,
    rect: canvasRect,
    effect: effect,
    intensity: intensity,
  );
  _paintDoodle(canvas, ui.Size(w, h), project.doodleStrokes);
}

void _paintShapeFrame({
  required ui.Canvas canvas,
  required ui.Image image,
  required PhotoProject project,
  required ui.Rect canvasRect,
  required ui.Paint filterPaint,
}) {
  final scale = project.frameShapeScale;
  final bounds = ui.Rect.fromCenter(
    center: canvasRect.center,
    width: canvasRect.width * scale,
    height: canvasRect.height * scale,
  );
  final path = buildFrameShapePath(project.frameShapeId, bounds);

  canvas.save();
  canvas.clipPath(path);
  final transform = project.frameImageTransform;
  final srcRect = coverFitSrcRect(
    imageWidth: image.width.toDouble(),
    imageHeight: image.height.toDouble(),
    destAspect: bounds.width / bounds.height,
    zoom: transform.scale,
    panX: transform.panX,
    panY: transform.panY,
  );
  canvas.drawImageRect(image, srcRect, bounds, filterPaint);
  canvas.restore();

  if (project.frameColor != null && project.frameWidth > 0) {
    canvas.drawPath(
      path,
      ui.Paint()
        ..color = ui.Color(project.frameColor!)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = project.frameWidth,
    );
  }
}

void _paintBackgroundFill({
  required ui.Canvas canvas,
  required ui.Rect rect,
  required PhotoProject project,
  required ui.Image image,
}) {
  final preset = backgroundPresetById(project.backgroundFillId);
  if (preset == null) {
    canvas.drawRect(
      rect,
      ui.Paint()..color = ui.Color(project.canvasBackgroundColor),
    );
    return;
  }
  paintBackgroundPreset(
    canvas: canvas,
    rect: rect,
    preset: preset,
    image: image,
  );
}

/// Cover-fits [bg] into [rect] as a custom canvas background.
void paintCustomBackgroundImage({
  required ui.Canvas canvas,
  required ui.Rect rect,
  required ui.Image bg,
}) {
  final src = coverFitSrcRect(
    imageWidth: bg.width.toDouble(),
    imageHeight: bg.height.toDouble(),
    destAspect: rect.width / rect.height,
  );
  canvas.save();
  canvas.clipRect(rect);
  canvas.drawImageRect(bg, src, rect, ui.Paint());
  canvas.restore();
}

/// Renders one [BackgroundPreset] into [rect] — shared by the real photo
/// canvas and the picker's own thumbnails, so a thumbnail always shows
/// exactly what tapping it will produce. [image] is only needed for
/// [BackgroundKind.blur] (nullable so a thumbnail can render before the
/// source photo has decoded — it just shows a plain fallback that frame).
void paintBackgroundPreset({
  required ui.Canvas canvas,
  required ui.Rect rect,
  required BackgroundPreset preset,
  required ui.Image? image,
}) {
  final w = rect.width;
  final h = rect.height;
  final minSide = math.min(w, h);

  switch (preset.kind) {
    case BackgroundKind.blur:
      if (image == null) {
        canvas.drawRect(rect, ui.Paint()..color = const ui.Color(0xFF9E9E9E));
        break;
      }
      final srcRect = coverFitSrcRect(
        imageWidth: image.width.toDouble(),
        imageHeight: image.height.toDouble(),
        destAspect: w / h,
      );
      canvas.save();
      canvas.clipRect(rect);
      canvas.drawImageRect(
        image,
        srcRect,
        rect,
        ui.Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: preset.blurSigma,
            sigmaY: preset.blurSigma,
          ),
      );
      canvas.restore();
      if (preset.darken > 0) {
        canvas.drawRect(
          rect,
          ui.Paint()
            ..color = ui.Color.fromARGB((255 * preset.darken).round(), 0, 0, 0),
        );
      }
    case BackgroundKind.gradientLinear:
      final angle = preset.angleDeg * math.pi / 180;
      final dx = math.cos(angle) * w / 2;
      final dy = math.sin(angle) * h / 2;
      final shader = ui.Gradient.linear(
        ui.Offset(rect.center.dx - dx, rect.center.dy - dy),
        ui.Offset(rect.center.dx + dx, rect.center.dy + dy),
        [ui.Color(preset.colorA), ui.Color(preset.colorB)],
      );
      canvas.drawRect(rect, ui.Paint()..shader = shader);
    case BackgroundKind.gradientRadial:
      final shader = ui.Gradient.radial(rect.center, minSide * 0.75, [
        ui.Color(preset.colorA),
        ui.Color(preset.colorB),
      ]);
      canvas.drawRect(rect, ui.Paint()..shader = shader);
    case BackgroundKind.patternDots:
      canvas.drawRect(rect, ui.Paint()..color = ui.Color(preset.colorA));
      final spacing = minSide * 0.08;
      final dotPaint = ui.Paint()
        ..color = ui.Color(preset.colorB).withValues(alpha: 0.55);
      for (var y = spacing / 2; y < h; y += spacing) {
        for (var x = spacing / 2; x < w; x += spacing) {
          canvas.drawCircle(ui.Offset(x, y), spacing * 0.15, dotPaint);
        }
      }
    case BackgroundKind.patternStripes:
      canvas.drawRect(rect, ui.Paint()..color = ui.Color(preset.colorA));
      final spacing = minSide * 0.1;
      final paint = ui.Paint()
        ..color = ui.Color(preset.colorB).withValues(alpha: 0.6);
      for (var x = 0.0; x < w + h; x += spacing * 2) {
        canvas.drawRect(ui.Rect.fromLTWH(x, 0, spacing, h), paint);
      }
    case BackgroundKind.patternGrid:
      canvas.drawRect(rect, ui.Paint()..color = ui.Color(preset.colorA));
      final spacing = minSide * 0.09;
      final paint = ui.Paint()
        ..color = ui.Color(preset.colorB).withValues(alpha: 0.5)
        ..strokeWidth = 1.5;
      for (var x = 0.0; x < w; x += spacing) {
        canvas.drawLine(ui.Offset(x, 0), ui.Offset(x, h), paint);
      }
      for (var y = 0.0; y < h; y += spacing) {
        canvas.drawLine(ui.Offset(0, y), ui.Offset(w, y), paint);
      }
    case BackgroundKind.patternChecker:
      final spacing = minSide * 0.09;
      canvas.drawRect(rect, ui.Paint()..color = ui.Color(preset.colorA));
      final paint = ui.Paint()..color = ui.Color(preset.colorB);
      var row = 0;
      for (var y = 0.0; y < h; y += spacing, row++) {
        var col = row.isOdd ? 1 : 0;
        for (var x = col * spacing; x < w; x += spacing * 2) {
          canvas.drawRect(ui.Rect.fromLTWH(x, y, spacing, spacing), paint);
        }
      }
    case BackgroundKind.patternWaves:
      canvas.drawRect(rect, ui.Paint()..color = ui.Color(preset.colorA));
      final paint = ui.Paint()
        ..color = ui.Color(preset.colorB).withValues(alpha: 0.5)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = minSide * 0.01;
      final waveH = minSide * 0.06;
      for (var y = -waveH; y < h + waveH; y += waveH * 2) {
        final path = ui.Path()..moveTo(-waveH, y);
        for (var x = -waveH; x < w + waveH * 2; x += waveH) {
          path.quadraticBezierTo(x + waveH / 2, y + waveH, x + waveH, y);
        }
        canvas.drawPath(path, paint);
      }
    case BackgroundKind.patternDiagonal:
      canvas.drawRect(rect, ui.Paint()..color = ui.Color(preset.colorA));
      final spacing = minSide * 0.07;
      final paint = ui.Paint()
        ..color = ui.Color(preset.colorB).withValues(alpha: 0.5)
        ..strokeWidth = spacing * 0.4;
      for (var x = -h; x < w; x += spacing) {
        canvas.drawLine(ui.Offset(x, 0), ui.Offset(x + h, h), paint);
      }
    case BackgroundKind.textureGrain:
    case BackgroundKind.textureNoiseSoft:
      canvas.drawRect(rect, ui.Paint()..color = ui.Color(preset.colorA));
      final count = (w * h / 180).round().clamp(200, 4000);
      final paint = ui.Paint();
      for (var i = 0; i < count; i++) {
        final x = _rng.nextDouble() * w;
        final y = _rng.nextDouble() * h;
        final v = _rng.nextBool() ? 255 : 0;
        paint.color = ui.Color.fromARGB(26, v, v, v);
        canvas.drawCircle(ui.Offset(x, y), 0.7, paint);
      }
    case BackgroundKind.texturePaper:
    case BackgroundKind.textureCanvas:
      canvas.drawRect(rect, ui.Paint()..color = ui.Color(preset.colorA));
      final spacing = minSide * 0.01;
      final paint = ui.Paint()..color = const ui.Color(0x11000000);
      for (var y = 0.0; y < h; y += spacing) {
        canvas.drawLine(ui.Offset(0, y), ui.Offset(w, y), paint);
      }
      for (var x = 0.0; x < w; x += spacing) {
        canvas.drawLine(ui.Offset(x, 0), ui.Offset(x, h), paint);
      }
    case BackgroundKind.textureMarble:
      final shader = ui.Gradient.radial(
        rect.center,
        minSide * 0.9,
        [
          ui.Color(preset.colorA),
          ui.Color(preset.colorB),
          ui.Color(preset.colorA),
        ],
        [0.0, 0.5, 1.0],
      );
      canvas.drawRect(rect, ui.Paint()..shader = shader);
      final veinPaint = ui.Paint()
        ..color = ui.Color(preset.colorB).withValues(alpha: 0.35)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = minSide * 0.004;
      for (var i = 0; i < 6; i++) {
        final startX = _rng.nextDouble() * w;
        final path = ui.Path()..moveTo(startX, 0);
        path.quadraticBezierTo(
          startX + (_rng.nextDouble() - 0.5) * w * 0.4,
          h / 2,
          startX + (_rng.nextDouble() - 0.5) * w * 0.6,
          h,
        );
        canvas.drawPath(path, veinPaint);
      }
  }
}

final _rng = math.Random(7);

void _paintEffectOverlay({
  required ui.Canvas canvas,
  required ui.Rect rect,
  required EffectDef? effect,
  required double intensity,
}) {
  if (effect == null) return;
  final w = rect.width;
  final h = rect.height;
  final minSide = math.min(w, h);

  if (effect.tintColor != null) {
    final base = ui.Color(effect.tintColor!);
    canvas.drawRect(
      rect,
      ui.Paint()
        ..color = base.withValues(alpha: (base.a) * intensity)
        ..blendMode = ui.BlendMode.srcOver,
    );
  }

  switch (effect.kind) {
    case EffectKind.noise:
      final count = (900 * intensity * effect.paramA).round();
      final paint = ui.Paint();
      for (var i = 0; i < count; i++) {
        final x = _rng.nextDouble() * w;
        final y = _rng.nextDouble() * h;
        final v = _rng.nextBool() ? 255 : 0;
        paint.color = ui.Color.fromARGB(60, v, v, v);
        canvas.drawCircle(ui.Offset(x, y), minSide * 0.0015, paint);
      }
    case EffectKind.scanlines:
      final spacing = math.max(2.0, minSide * 0.012 / effect.paramA);
      final paint = ui.Paint()
        ..color = ui.Color.fromARGB((90 * intensity).round(), 0, 0, 0);
      for (var y = 0.0; y < h; y += spacing) {
        canvas.drawRect(ui.Rect.fromLTWH(0, y, w, spacing / 2), paint);
      }
    case EffectKind.vignette:
      final shader = ui.Gradient.radial(
        rect.center,
        minSide * (0.75 / effect.paramA),
        [
          const ui.Color(0x00000000),
          ui.Color.fromARGB((200 * intensity).round(), 0, 0, 0),
        ],
        [0.5, 1.0],
      );
      canvas.drawRect(rect, ui.Paint()..shader = shader);
    case EffectKind.flicker:
      canvas.drawRect(
        rect,
        ui.Paint()
          ..color = ui.Color.fromARGB((70 * intensity).round(), 255, 255, 255)
          ..blendMode = ui.BlendMode.screen,
      );
      final shader = ui.Gradient.radial(
        rect.center,
        minSide * 0.8,
        [
          const ui.Color(0x00000000),
          ui.Color.fromARGB((140 * intensity).round(), 0, 0, 0),
        ],
        [0.55, 1.0],
      );
      canvas.drawRect(rect, ui.Paint()..shader = shader);
    case EffectKind.grid:
      final spacing = math.max(4.0, minSide * 0.1 / effect.paramA);
      final paint = ui.Paint()
        ..color = ui.Color.fromARGB((90 * intensity).round(), 255, 255, 255)
        ..strokeWidth = 1;
      for (var x = 0.0; x < w; x += spacing) {
        canvas.drawLine(ui.Offset(x, 0), ui.Offset(x, h), paint);
      }
      for (var y = 0.0; y < h; y += spacing) {
        canvas.drawLine(ui.Offset(0, y), ui.Offset(w, y), paint);
      }
    case EffectKind.confetti:
      const colors = <int>[
        0xFFFF5252,
        0xFFFFD740,
        0xFF69F0AE,
        0xFF40C4FF,
        0xFFE040FB,
      ];
      final count = (70 * intensity * effect.paramA).round();
      for (var i = 0; i < count; i++) {
        final x = _rng.nextDouble() * w;
        final y = _rng.nextDouble() * h;
        final size = minSide * (0.01 + _rng.nextDouble() * 0.015);
        final angle = _rng.nextDouble() * math.pi;
        final paint = ui.Paint()
          ..color = ui.Color(colors[i % colors.length]).withValues(alpha: 0.85);
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(angle);
        canvas.drawRect(
          ui.Rect.fromCenter(
            center: ui.Offset.zero,
            width: size,
            height: size * 0.4,
          ),
          paint,
        );
        canvas.restore();
      }
    case EffectKind.rain:
      final tint = effect.tintColor != null
          ? ui.Color(effect.tintColor!)
          : const ui.Color(0xFFFFFFFF);
      final count = (120 * intensity * effect.paramA).round();
      final paint = ui.Paint()
        ..color = tint.withValues(alpha: 0.35)
        ..strokeWidth = minSide * 0.0015;
      for (var i = 0; i < count; i++) {
        final x = _rng.nextDouble() * w;
        final y = _rng.nextDouble() * h;
        final len = minSide * (0.02 + _rng.nextDouble() * 0.03);
        canvas.drawLine(
          ui.Offset(x, y),
          ui.Offset(x - len * 0.15, y + len),
          paint,
        );
      }
    case EffectKind.lightLeak:
      final tint = effect.tintColor != null
          ? ui.Color(effect.tintColor!)
          : const ui.Color(0xFFFFB74D);
      final shader = ui.Gradient.radial(
        ui.Offset(w * 0.85, h * 0.1),
        minSide * (0.8 * effect.paramA),
        [tint.withValues(alpha: 0.55 * intensity), tint.withValues(alpha: 0.0)],
      );
      canvas.drawRect(
        rect,
        ui.Paint()
          ..shader = shader
          ..blendMode = ui.BlendMode.screen,
      );
    case EffectKind.warmTint:
      canvas.drawRect(
        rect,
        ui.Paint()
          ..color = ui.Color.fromARGB(
            (90 * intensity * effect.paramA).round(),
            255,
            140,
            60,
          )
          ..blendMode = ui.BlendMode.softLight,
      );
    case EffectKind.coolTint:
      canvas.drawRect(
        rect,
        ui.Paint()
          ..color = ui.Color.fromARGB(
            (90 * intensity * effect.paramA).round(),
            60,
            140,
            255,
          )
          ..blendMode = ui.BlendMode.softLight,
      );
    case EffectKind.fade:
      canvas.drawRect(
        rect,
        ui.Paint()
          ..color = ui.Color.fromARGB((80 * intensity).round(), 255, 255, 255)
          ..blendMode = ui.BlendMode.softLight,
      );
    case EffectKind.dateStamp:
      final builder =
          ui.ParagraphBuilder(
              ui.ParagraphStyle(
                textAlign: ui.TextAlign.right,
                fontSize: minSide * 0.045,
              ),
            )
            ..pushStyle(ui.TextStyle(color: const ui.Color(0xFFFFD54F)))
            ..addText(_stampDate());
      final paragraph = builder.build()
        ..layout(ui.ParagraphConstraints(width: w - minSide * 0.08));
      canvas.drawParagraph(
        paragraph,
        ui.Offset(minSide * 0.04, h - paragraph.height - minSide * 0.05),
      );
    case EffectKind.rgbSplit:
    case EffectKind.ghost:
    case EffectKind.splitMirror:
      break; // handled in paintPhotoBase (needs the source image).
  }
}

String _stampDate() {
  final now = DateTime.now();
  return "${now.month.toString().padLeft(2, '0')} ${now.day.toString().padLeft(2, '0')} "
      "'${(now.year % 100).toString().padLeft(2, '0')}";
}

void _paintDoodle(ui.Canvas canvas, ui.Size size, List<DoodleStroke> strokes) {
  if (strokes.isEmpty) return;
  final scale = size.width / 1000.0;
  // Grouped into its own layer so an eraser stroke's BlendMode.clear only
  // punches through ink from EARLIER strokes in this doodle layer — without
  // saveLayer, clearing would punch through to the photo underneath instead
  // (there's no separate "doodle layer" pixel buffer otherwise).
  canvas.saveLayer(ui.Rect.fromLTWH(0, 0, size.width, size.height), ui.Paint());
  for (final stroke in strokes) {
    if (stroke.points.length < 2) continue;
    final path = ui.Path()
      ..moveTo(
        stroke.points.first.x * size.width,
        stroke.points.first.y * size.height,
      );
    for (final point in stroke.points.skip(1)) {
      path.lineTo(point.x * size.width, point.y * size.height);
    }
    canvas.drawPath(
      path,
      ui.Paint()
        ..color = stroke.isEraser
            ? const ui.Color(0xFFFFFFFF)
            : ui.Color(stroke.colorArgb)
        ..blendMode = stroke.isEraser
            ? ui.BlendMode.clear
            : ui.BlendMode.srcOver
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = stroke.strokeWidth * scale
        ..strokeCap = ui.StrokeCap.round
        ..strokeJoin = ui.StrokeJoin.round,
    );
  }
  canvas.restore();
}
