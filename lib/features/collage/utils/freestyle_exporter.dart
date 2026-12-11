// Composites a [FreestyleProject] into a single PNG using dart:ui — same
// approach as `collage_exporter.dart`, but each item is drawn centered at
// its own normalized position/rotation/size (BoxFit.contain, no cropping)
// instead of into a fixed grid cell.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../../export/utils/text_layer_rasterizer.dart';
import '../../photo/models/doodle_stroke.dart';
import '../../photo/models/photo_export_options.dart';
import '../../projects/models/filter_catalog.dart';
import '../models/freestyle_project.dart';
import 'collage_exporter.dart' show coverFitSrcRect;

const _kFreestyleCanvasLongSide = 1600.0;

/// Renders [project] to PNG/JPG/WebP and returns its path.
Future<String> exportFreestyleProject(
  FreestyleProject project, {
  PhotoExportOptions options = const PhotoExportOptions(),
}) async {
  var ratio = project.canvasRatio <= 0 ? 1.0 : project.canvasRatio;
  final presetAspect = options.targetAspect;
  if (presetAspect != null) ratio = presetAspect;
  final width = ratio >= 1
      ? _kFreestyleCanvasLongSide
      : _kFreestyleCanvasLongSide * ratio;
  final height = ratio >= 1
      ? _kFreestyleCanvasLongSide / ratio
      : _kFreestyleCanvasLongSide;
  final minSide = width < height ? width : height;

  final canvasRect = ui.Rect.fromLTWH(0, 0, width, height);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, canvasRect);

  // Whole-canvas filter wraps background+items+doodle (never the
  // text/sticker overlay or the canvas border) — same convention
  // collage_exporter.dart uses for the grid collage's own filter.
  final look = project.filter.toPreviewLook(
    filterPresetName: FilterCatalog.presetNameForId(project.filter.filterId),
  );
  canvas.saveLayer(
    canvasRect,
    ui.Paint()..colorFilter = ui.ColorFilter.matrix(look.colorMatrix()),
  );

  canvas.drawRect(
    canvasRect,
    ui.Paint()..color = ui.Color(project.backgroundColor),
  );

  // AI Blend's locked base layer — see FreestyleProject.backgroundImagePath
  // doc comment. Drawn BEFORE every overlay item, cover-fit to the full
  // canvas, exactly like the live preview's Positioned.fill.
  if (project.backgroundImagePath != null) {
    final bgBytes = await File(project.backgroundImagePath!).readAsBytes();
    final bgCodec = await ui.instantiateImageCodec(bgBytes);
    final bgFrame = await bgCodec.getNextFrame();
    final bgImage = bgFrame.image;
    final bgSrcRect = coverFitSrcRect(
      imageWidth: bgImage.width.toDouble(),
      imageHeight: bgImage.height.toDouble(),
      destAspect: width / height,
    );
    canvas.drawImageRect(bgImage, bgSrcRect, canvasRect, ui.Paint());
    bgImage.dispose();
  }

  final sorted = [...project.items]
    ..sort((a, b) => a.zIndex.compareTo(b.zIndex));
  for (final item in sorted) {
    final bytes = await File(item.imagePath).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;

    // boxW/boxH — a real crop ratio (item.cropAspect) reshapes the box
    // into a rectangle instead of forcing it square, mirroring the live
    // tile's rendering exactly so the export matches the preview.
    final boxW = item.sizeFraction * minSide;
    final boxH = item.cropAspect != null ? boxW / item.cropAspect! : boxW;
    final ui.Rect localRect;
    final ui.Rect srcRect;
    if (item.cropEnabled) {
      // Crop fills the full box (cover-fit) — same math the grid collage
      // uses per-cell, reused here instead of reimplemented.
      localRect = ui.Rect.fromCenter(
        center: ui.Offset.zero,
        width: boxW,
        height: boxH,
      );
      srcRect = coverFitSrcRect(
        imageWidth: image.width.toDouble(),
        imageHeight: image.height.toDouble(),
        destAspect: boxW / boxH,
        zoom: item.cropZoom,
        panX: item.cropPanX,
        panY: item.cropPanY,
      );
    } else {
      final aspect = image.width / image.height;
      final boxAspect = boxW / boxH;
      final destW = aspect >= boxAspect ? boxW : boxH * aspect;
      final destH = aspect >= boxAspect ? boxW / aspect : boxH;
      localRect = ui.Rect.fromCenter(
        center: ui.Offset.zero,
        width: destW,
        height: destH,
      );
      srcRect = ui.Rect.fromLTWH(
        0,
        0,
        image.width.toDouble(),
        image.height.toDouble(),
      );
    }

    canvas.save();
    canvas.translate(item.cx * width, item.cy * height);
    canvas.rotate(item.rotation);
    canvas.scale(item.flipH ? -1.0 : 1.0, item.flipV ? -1.0 : 1.0);
    if (item.outlineColor != null) {
      canvas.drawRect(
        localRect.inflate(item.outlineWidth / 2),
        ui.Paint()..color = ui.Color(item.outlineColor!),
      );
    }
    // AI Blend's own per-item blend mode/opacity — stays Normal/1.0 (a
    // visual no-op) for plain Freestyle items.
    final itemPaint = ui.Paint()
      ..blendMode = item.blendMode
      ..color = ui.Color.fromARGB(
        (item.opacity.clamp(0.0, 1.0) * 255).round(),
        255,
        255,
        255,
      );
    final boxRect = ui.Rect.fromCenter(
      center: ui.Offset.zero,
      width: boxW,
      height: boxH,
    );
    final feather = item.edgeFeather;
    if (feather > 0) {
      canvas.saveLayer(
        boxRect.inflate(feather * 2),
        ui.Paint()
          ..imageFilter = ui.ImageFilter.blur(sigmaX: feather, sigmaY: feather),
      );
    }
    if (item.eraseStrokes.isEmpty) {
      canvas.drawImageRect(image, srcRect, localRect, itemPaint);
    } else {
      // Cutout tool — manual eraser, same BlendMode.clear-inside-saveLayer
      // trick as the photo editor's doodle eraser, just punching holes in
      // THIS image instead of in a separate ink layer.
      canvas.saveLayer(boxRect, ui.Paint());
      canvas.drawImageRect(image, srcRect, localRect, itemPaint);
      _paintEraseStrokes(
        canvas,
        boxW,
        boxH,
        item.eraseStrokes,
        item.eraseFeather,
      );
      canvas.restore();
    }
    if (feather > 0) {
      canvas.restore();
    }
    if (item.borderColor != null) {
      final borderRRect = ui.RRect.fromRectAndRadius(
        localRect,
        ui.Radius.circular(item.borderRoundness),
      );
      canvas.drawRRect(
        borderRRect,
        ui.Paint()
          ..color = ui.Color(item.borderColor!)
          ..style = ui.PaintingStyle.stroke
          ..strokeWidth = item.borderWidth,
      );
    }
    canvas.restore();
    image.dispose();
  }

  _paintFreestyleDoodle(canvas, ui.Size(width, height), project.doodleStrokes);
  canvas.restore(); // closes the filter saveLayer opened above.

  // Canvas-level Border — drawn AFTER the filter restore so it's never
  // tinted, same as the live widget (outside its ColorFiltered).
  if (project.borderColor != null) {
    canvas.drawRect(
      canvasRect,
      ui.Paint()
        ..color = ui.Color(project.borderColor!)
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = project.borderWidth,
    );
  }

  for (final sticker in project.stickerLayers) {
    final overlay = sticker.isEmoji
        ? await rasterizeEmojiSticker(
            layer: sticker,
            outputWidth: width.round(),
            outputHeight: height.round(),
          )
        : sticker.isLottie
            ? await rasterizeLottieSticker(
                layer: sticker,
                outputWidth: width.round(),
                outputHeight: height.round(),
              )
            : await rasterizeImageSticker(
                layer: sticker,
                outputWidth: width.round(),
                outputHeight: height.round(),
                allowAnimatedFirstFrame: true,
              );
    if (overlay == null) continue;
    await _drawFreestyleOverlay(
      canvas: canvas,
      overlay: overlay,
      x: sticker.x,
      y: sticker.y,
      rotationDegrees: sticker.rotation,
      canvasWidth: width.round(),
      canvasHeight: height.round(),
    );
  }

  for (final text in project.textLayers) {
    final overlay = await rasterizeTextLayer(
      layer: text,
      outputWidth: width.round(),
      outputHeight: height.round(),
      canvasWidth: width.round(),
      canvasHeight: height.round(),
    );
    if (overlay == null) continue;
    await _drawFreestyleOverlay(
      canvas: canvas,
      overlay: overlay,
      x: text.x,
      y: text.y,
      rotationDegrees: text.rotation,
      canvasWidth: width.round(),
      canvasHeight: height.round(),
    );
  }

  final picture = recorder.endRecording();
  final finalImage = await picture.toImage(width.round(), height.round());
  final byteData = await finalImage.toByteData(format: ui.ImageByteFormat.png);
  finalImage.dispose();
  picture.dispose();

  if (byteData == null) {
    throw StateError('Failed to encode the freestyle collage.');
  }

  final pngBytes = byteData.buffer.asUint8List();
  final dir = await getTemporaryDirectory();
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final outPath =
      '${dir.path}/clipkit_freestyle_$stamp.${options.fileExtension}';
  if (options.format == PhotoExportFormat.png) {
    await File(outPath).writeAsBytes(pngBytes);
  } else {
    final decoded = img.decodePng(pngBytes);
    if (decoded == null) {
      throw StateError('Failed to convert freestyle export.');
    }
    final quality = options.jpgQuality.clamp(40, 100);
    final bytes = options.format == PhotoExportFormat.webp
        ? img.encodeWebP(decoded, quality: quality)
        : img.encodeJpg(decoded.convert(numChannels: 3), quality: quality);
    await File(outPath).writeAsBytes(bytes);
  }
  return outPath;
}

/// Whole-canvas doodle overlay — same stroke/eraser math as the live
/// `_CollageDoodlePainter` and `collage_exporter.dart`'s own
/// `_paintCollageDoodle`, reused here instead of reimplemented.
void _paintFreestyleDoodle(
  ui.Canvas canvas,
  ui.Size size,
  List<DoodleStroke> strokes,
) {
  if (strokes.isEmpty) return;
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
        ..strokeWidth = stroke.strokeWidth
        ..strokeCap = ui.StrokeCap.round
        ..strokeJoin = ui.StrokeJoin.round,
    );
  }
  canvas.restore();
}

/// Draws a rasterized text/sticker overlay centered at normalized ([x],[y])
/// in -1..1 space — same as `collage_exporter.dart`'s own
/// `_drawCollageOverlay`.
Future<void> _drawFreestyleOverlay({
  required ui.Canvas canvas,
  required RasterizedOverlay overlay,
  required double x,
  required double y,
  required int rotationDegrees,
  required int canvasWidth,
  required int canvasHeight,
}) async {
  final codec = await ui.instantiateImageCodec(overlay.pngBytes);
  final frame = await codec.getNextFrame();
  final image = frame.image;

  final centerX = (x + 1) / 2 * canvasWidth;
  final centerY = (y + 1) / 2 * canvasHeight;

  canvas.save();
  canvas.translate(centerX, centerY);
  if (rotationDegrees != 0) {
    canvas.rotate(rotationDegrees * math.pi / 180);
  }
  canvas.translate(-image.width / 2, -image.height / 2);
  canvas.drawImage(image, ui.Offset.zero, ui.Paint());
  canvas.restore();
  image.dispose();
}

/// Points are normalized 0..1 against the item's own box (top-left
/// origin) — same convention regardless of crop/contain fit or box shape
/// — so this maps them to the box-centered-at-zero local space every item
/// is drawn in. Stroke width scales off the smaller dimension, mirroring
/// the live `_FreestyleCutoutPainter`.
void _paintEraseStrokes(
  ui.Canvas canvas,
  double boxW,
  double boxH,
  List<DoodleStroke> strokes,
  double feather,
) {
  final scale = (boxW < boxH ? boxW : boxH) / 1000.0;
  for (final stroke in strokes) {
    if (stroke.points.length < 2) continue;
    final path = ui.Path()
      ..moveTo(
        (stroke.points.first.x - 0.5) * boxW,
        (stroke.points.first.y - 0.5) * boxH,
      );
    for (final point in stroke.points.skip(1)) {
      path.lineTo((point.x - 0.5) * boxW, (point.y - 0.5) * boxH);
    }
    canvas.drawPath(
      path,
      ui.Paint()
        ..color = const ui.Color(0xFFFFFFFF)
        ..blendMode = ui.BlendMode.clear
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = stroke.strokeWidth * scale
        ..strokeCap = ui.StrokeCap.round
        ..strokeJoin = ui.StrokeJoin.round
        // Feathering — same soft-edge blur the live cutout preview uses,
        // so Save matches exactly what was shown while erasing.
        ..maskFilter = feather > 0
            ? ui.MaskFilter.blur(ui.BlurStyle.normal, feather * scale)
            : null,
    );
  }
}
