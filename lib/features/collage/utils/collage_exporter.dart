// Composites a [CollageProject] into a single PNG using dart:ui — same
// proven approach as `photo_exporter.dart` (no FFmpeg, no filter_complex
// risk; each cell's image is just drawn into its rect with a cover-fit
// crop, rotated/flipped/rounded as the user set).

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../../export/utils/text_layer_rasterizer.dart';
import '../../photo/models/doodle_stroke.dart';
import '../../photo/models/photo_export_options.dart';
import '../../projects/models/filter_catalog.dart';
import '../models/collage_project.dart';

/// Output canvas long edge in pixels; the short edge follows [canvasRatio].
const _kCollageCanvasLongSide = 1600.0;

/// Renders [project] to PNG/JPG and returns its path.
Future<String> exportCollageProject(
  CollageProject project, {
  PhotoExportOptions options = const PhotoExportOptions(),
}) async {
  var ratio = project.canvasRatio <= 0 ? 1.0 : project.canvasRatio;
  final presetAspect = options.targetAspect;
  if (presetAspect != null) ratio = presetAspect;
  final width = ratio >= 1
      ? _kCollageCanvasLongSide
      : _kCollageCanvasLongSide * ratio;
  final height = ratio >= 1
      ? _kCollageCanvasLongSide / ratio
      : _kCollageCanvasLongSide;

  final canvasRect = ui.Rect.fromLTWH(0, 0, width, height);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, canvasRect);

  // The whole-collage filter wraps background+grid+doodle (never the
  // text/sticker overlay, same convention `photo_exporter.dart` uses for
  // its own filter vs. its text/sticker layers) — isolated in its own
  // layer so the ColorFilter applies to everything painted before restore.
  final look = project.filter.toPreviewLook(
    filterPresetName: FilterCatalog.presetNameForId(project.filter.filterId),
  );
  canvas.saveLayer(
    canvasRect,
    ui.Paint()..colorFilter = ui.ColorFilter.matrix(look.colorMatrix()),
  );

  // Background shows through the inter-cell spacing.
  canvas.drawRect(
    canvasRect,
    ui.Paint()..color = ui.Color(project.backgroundColor),
  );

  // Outer border insets the whole grid from the canvas edge FIRST — cell
  // fractions then map against that smaller area, so inner (between-cell)
  // and outer (edge) spacing can be sized independently instead of sharing
  // one value.
  final outer = project.outerSpacing.clamp(
    0.0,
    math.min(width, height) / 2 - 1,
  );
  final gridWidth = width - outer * 2;
  final gridHeight = height - outer * 2;
  final half = project.spacing / 2;
  for (var i = 0; i < project.layout.cells.length; i++) {
    final path = project.imagePaths[i];
    if (path == null) continue;
    final cell = project.layout.cells[i];
    final rect = ui.Rect.fromLTWH(
      outer + cell.x * gridWidth,
      outer + cell.y * gridHeight,
      cell.width * gridWidth,
      cell.height * gridHeight,
    ).deflate(half);
    if (rect.width <= 0 || rect.height <= 0) continue;

    final transform = project.transforms[i];
    final odd = transform.quarterTurns.isOdd;

    // Decode no larger than what ends up on the canvas: a 12MP photo in a
    // small cell would otherwise cost ~48MB per cell. Only one target side
    // is given so the codec keeps the aspect ratio (EXIF-safe), and the
    // draw math below only uses the decoded image's own width/height.
    final bytes = await File(path).readAsBytes();
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    final neededLongSide =
        math.max(rect.width, rect.height) * math.max(1.0, transform.scale);
    final nativeLongSide = math.max(descriptor.width, descriptor.height);
    final shrink = nativeLongSide > neededLongSide.ceil() && neededLongSide > 0;
    final codec = await descriptor.instantiateCodec(
      targetWidth: shrink && descriptor.width >= descriptor.height
          ? math.max(
              1,
              (descriptor.width * neededLongSide / nativeLongSide).round(),
            )
          : null,
      targetHeight: shrink && descriptor.width < descriptor.height
          ? math.max(
              1,
              (descriptor.height * neededLongSide / nativeLongSide).round(),
            )
          : null,
    );
    final frame = await codec.getNextFrame();
    final image = frame.image;
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();

    // When rotated 90°/270°, the content's local width/height swap relative
    // to the cell rect — lay out against that swapped box so the rotated
    // image still lines up with the cell.
    final drawWidth = odd ? rect.height : rect.width;
    final drawHeight = odd ? rect.width : rect.height;

    // No auto-crop — this ALWAYS draws the full, un-cropped source image
    // (srcRect = the whole image), contain-fit into the cell at
    // transform.scale 1.0 (letterboxed, exactly what's shown live). Zoom
    // and pan only change the DESTINATION size/position (which then
    // overflows the clip as it grows), never which pixels are sampled —
    // cropping only happens as a side effect of the user zooming in
    // themselves, never automatically. Mirrors the live cell tile's own
    // Transform.scale(child: FractionalTranslation(child: Image)) stack
    // exactly: a translation fraction of the box size, then the whole
    // thing scaled around center, works out to a net pixel shift of
    // `pan * (scale - 1) / 2 * boxSize`.
    final containScale = math.min(
      drawWidth / image.width,
      drawHeight / image.height,
    );
    final dispScale = containScale * transform.scale;
    final dispWidth = image.width * dispScale;
    final dispHeight = image.height * dispScale;
    final shiftX = transform.panX * (transform.scale - 1) / 2 * drawWidth;
    final shiftY = transform.panY * (transform.scale - 1) / 2 * drawHeight;

    canvas.save();
    canvas.clipRRect(
      ui.RRect.fromRectAndRadius(
        rect,
        ui.Radius.circular(project.cornerRadius),
      ),
    );
    canvas.translate(rect.center.dx, rect.center.dy);
    if (transform.quarterTurns != 0) {
      canvas.rotate(transform.quarterTurns * math.pi / 2);
    }
    canvas.scale(transform.flipH ? -1.0 : 1.0, transform.flipV ? -1.0 : 1.0);
    final srcRect = ui.Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final destRect = ui.Rect.fromCenter(
      center: ui.Offset(shiftX, shiftY),
      width: dispWidth,
      height: dispHeight,
    );
    final cellLook = project.cellFilterAt(i).toPreviewLook(
      filterPresetName: FilterCatalog.presetNameForId(
        project.cellFilterAt(i).filterId,
      ),
    );
    final cellPaint = ui.Paint()
      ..colorFilter = ui.ColorFilter.matrix(cellLook.colorMatrix());
    canvas.drawImageRect(image, srcRect, destRect, cellPaint);
    canvas.restore();
    image.dispose();
  }

  _paintCollageDoodle(canvas, ui.Size(width, height), project.doodleStrokes);
  canvas.restore(); // closes the filter saveLayer opened above.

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
    await _drawCollageOverlay(
      canvas: canvas,
      overlay: overlay,
      x: sticker.x,
      y: sticker.y,
      rotationDegrees: sticker.rotation,
      canvasWidth: width.round(),
      canvasHeight: height.round(),
    );
  }

  // Reference preview width (~360 logical px) so exported text size, pill
  // padding, stroke, and drop shadow match the live collage canvas 1:1.
  final textPreviewScale = width / 360.0;
  for (final text in project.textLayers) {
    final overlay = await rasterizeTextLayer(
      layer: text,
      outputWidth: width.round(),
      outputHeight: height.round(),
      canvasWidth: width.round(),
      canvasHeight: height.round(),
      pixelRatio: 1.0,
      previewScale: textPreviewScale,
    );
    if (overlay == null) continue;
    await _drawCollageOverlay(
      canvas: canvas,
      overlay: overlay,
      x: text.x,
      y: text.y,
      rotationDegrees: text.rotation,
      canvasWidth: width.round(),
      canvasHeight: height.round(),
      alignment: text.alignment,
      useAlignBounds: true,
    );
  }

  final picture = recorder.endRecording();
  final finalImage = await picture.toImage(width.round(), height.round());
  final byteData = await finalImage.toByteData(format: ui.ImageByteFormat.png);
  finalImage.dispose();
  picture.dispose();

  if (byteData == null) {
    throw StateError('Failed to encode the collage.');
  }

  final pngBytes = byteData.buffer.asUint8List();
  final dir = await getTemporaryDirectory();
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final outPath =
      '${dir.path}/clipkit_collage_$stamp.${options.fileExtension}';
  if (options.format == PhotoExportFormat.png) {
    await File(outPath).writeAsBytes(pngBytes);
  } else {
    final decoded = img.decodePng(pngBytes);
    if (decoded == null) {
      throw StateError('Failed to convert collage export.');
    }
    final quality = options.jpgQuality.clamp(40, 100);
    final bytes = options.format == PhotoExportFormat.webp
        ? img.encodeWebP(decoded, quality: quality)
        : img.encodeJpg(decoded.convert(numChannels: 3), quality: quality);
    await File(outPath).writeAsBytes(bytes);
  }
  return outPath;
}

/// Whole-collage doodle overlay — same stroke/eraser math as the live
/// `_CollageDoodlePainter` (collage_editor_screen.dart) and the photo
/// editor's own `_paintDoodle` (photo_compositor.dart): grouped into its
/// own layer so an eraser stroke's `BlendMode.clear` only erases earlier
/// INK here, never the grid photos underneath.
void _paintCollageDoodle(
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

/// Computes the canvas center point for a rasterized text/sticker overlay.
///
/// When [useAlignBounds] is true (text overlays), matches Flutter's
/// `Align(alignment: Alignment(x, y))` + `FractionalTranslation` used by
/// `TransformableTextLayer` so exported captions sit in the exact same
/// safe-zone position without clipping off canvas edges.
ui.Offset computeOverlayExportCenter({
  required double x,
  required double y,
  required double overlayWidth,
  required double overlayHeight,
  required double canvasWidth,
  required double canvasHeight,
  String alignment = 'center',
  bool useAlignBounds = false,
}) {
  if (!useAlignBounds) {
    return ui.Offset(
      (x + 1) / 2 * canvasWidth,
      (y + 1) / 2 * canvasHeight,
    );
  }
  final alignOffsetX = switch (alignment) {
    'left' => overlayWidth * 0.5,
    'right' => -overlayWidth * 0.5,
    _ => 0.0,
  };
  final centerX =
      (x + 1) / 2 * (canvasWidth - overlayWidth) +
      overlayWidth / 2 +
      alignOffsetX;
  final centerY =
      (y + 1) / 2 * (canvasHeight - overlayHeight) + overlayHeight / 2;
  return ui.Offset(centerX, centerY);
}

/// Draws a rasterized text/sticker overlay centered at normalized ([x],[y])
/// in -1..1 space (matches [TextLayer]/[StickerLayer] position convention).
Future<void> _drawCollageOverlay({
  required ui.Canvas canvas,
  required RasterizedOverlay overlay,
  required double x,
  required double y,
  required int rotationDegrees,
  required int canvasWidth,
  required int canvasHeight,
  String alignment = 'center',
  bool useAlignBounds = false,
}) async {
  final codec = await ui.instantiateImageCodec(overlay.pngBytes);
  final frame = await codec.getNextFrame();
  final image = frame.image;

  final center = computeOverlayExportCenter(
    x: x,
    y: y,
    overlayWidth: image.width.toDouble(),
    overlayHeight: image.height.toDouble(),
    canvasWidth: canvasWidth.toDouble(),
    canvasHeight: canvasHeight.toDouble(),
    alignment: alignment,
    useAlignBounds: useAlignBounds,
  );

  canvas.save();
  canvas.translate(center.dx, center.dy);
  if (rotationDegrees != 0) {
    canvas.rotate(rotationDegrees * math.pi / 180);
  }
  canvas.translate(-image.width / 2, -image.height / 2);
  canvas.drawImage(image, ui.Offset.zero, ui.Paint());
  canvas.restore();
  image.dispose();
}

/// Computes the effective width/height aspect ratio of cell [index] in
/// [project], matching [exportCollageProject] and the live collage canvas.
double computeCollageCellAspect(CollageProject project, int index) {
  if (index < 0 || index >= project.layout.cells.length) {
    return project.canvasRatio;
  }
  final cell = project.layout.cells[index];
  final ratio = project.canvasRatio <= 0 ? 1.0 : project.canvasRatio;
  // Reference preview canvas size (~360px wide) so inner/outer spacing
  // proportions match the on-screen collage grid closely.
  const refW = 360.0;
  final refH = refW / ratio;
  final outer = project.outerSpacing.clamp(
    0.0,
    math.min(refW, refH) / 2 - 1,
  );
  final gridW = refW - outer * 2;
  final gridH = refH - outer * 2;
  final half = project.spacing / 2;
  final cellW = math.max(1.0, cell.width * gridW - half * 2);
  final cellH = math.max(1.0, cell.height * gridH - half * 2);
  return cellW / cellH;
}

/// Computes a smart face/subject-priority [CollageCellTransform] for a cell of
/// aspect ratio [cellAspect] displaying a source photo of size
/// ([imageWidth] x [imageHeight]).
///
/// - Scales the photo to fill the cell cleanly (`coverScale / containScale`,
///   clamped to `1.0..6.0`) so narrow vertical strips and wide horizontal slots
///   have no awkward letterbox bars.
/// - Centers the detected face bounding box (or upper-center subject heuristic
///   when [faceCenterX]/[faceCenterY] are null or [hasFace] is false) inside
///   the visible frame with safe headroom, while clamping pan shifts so photo
///   edges never pull inside the cell leaving blank gaps.
/// - Exact inverse of both `_CollageCellTile` (live preview) and
///   [exportCollageProject] (file export), guaranteeing WYSIWYG parity.
CollageCellTransform computeSmartCellTransform({
  required double imageWidth,
  required double imageHeight,
  required double cellAspect,
  double? faceCenterX,
  double? faceCenterY,
  double faceWidth = 0.0,
  double faceHeight = 0.0,
  bool hasFace = true,
  double minScale = 1.0,
}) {
  if (imageWidth <= 0 || imageHeight <= 0 || cellAspect <= 0) {
    return CollageCellTransform.identity;
  }

  final drawWidth = cellAspect;
  const drawHeight = 1.0;
  final containScale = math.min(
    drawWidth / imageWidth,
    drawHeight / imageHeight,
  );
  final coverScale = math.max(
    drawWidth / imageWidth,
    drawHeight / imageHeight,
  );
  final fillScale = (coverScale / containScale).clamp(1.0, 6.0);
  final targetScale = math.max(fillScale, minScale).clamp(1.0, 6.0);

  final dispScale = containScale * targetScale;
  final dispWidth = imageWidth * dispScale;
  final dispHeight = imageHeight * dispScale;

  final subjectX = faceCenterX ?? (imageWidth * 0.5);
  final subjectY = faceCenterY ?? (imageHeight * 0.36);

  // Subtle upward headroom bias when a face is present so forehead/hair stay
  // comfortably inside the top edge rather than sitting tight against it.
  final headroomBiasY = hasFace ? -0.04 * drawHeight : 0.0;
  final desiredShiftX = -(subjectX - imageWidth / 2) * dispScale;
  final desiredShiftY =
      -(subjectY - imageHeight / 2) * dispScale + headroomBiasY;

  // Never pan past the image's own edges (keeps zero blank margin gaps).
  final maxShiftX = math.max(0.0, (dispWidth - drawWidth) / 2);
  final maxShiftY = math.max(0.0, (dispHeight - drawHeight) / 2);
  final shiftX = desiredShiftX.clamp(-maxShiftX, maxShiftX);
  final shiftY = desiredShiftY.clamp(-maxShiftY, maxShiftY);

  if (targetScale <= 1.0001) {
    return const CollageCellTransform(scale: 1.0, userAdjusted: false);
  }

  final panDenomX = (targetScale - 1) / 2 * drawWidth;
  final panDenomY = (targetScale - 1) / 2 * drawHeight;
  final panX = panDenomX == 0 ? 0.0 : shiftX / panDenomX;
  final panY = panDenomY == 0 ? 0.0 : shiftY / panDenomY;

  return CollageCellTransform(
    scale: targetScale,
    panX: panX,
    panY: panY,
    userAdjusted: false,
  );
}

/// Inverse of this file's own cell-drawing math (`containScale`/`shiftX`/
/// `shiftY` in [exportCollageProject]) — given where a face sits in the SOURCE
/// image, solves for the [CollageCellTransform] (scale fixed at
/// [targetScale]) that puts that face at the cell's own center once
/// rendered. [cellAspect] is the cell's own width/height (same convention
/// `coverFitSrcRect`'s `destAspect` uses) — only its ratio matters, not
/// absolute pixels. Only meaningful for `quarterTurns == 0` (an unrotated
/// cell); callers should reset rotation before calling this.
///
/// Pure math, exposed (no leading `_`) so it's unit-testable without
/// decoding images.
CollageCellTransform computeFaceCenterTransform({
  required double imageWidth,
  required double imageHeight,
  required double faceCenterX,
  required double faceCenterY,
  required double cellAspect,
  double targetScale = 1.5,
}) {
  final drawWidth = cellAspect;
  const drawHeight = 1.0;
  final containScale = math.min(drawWidth / imageWidth, drawHeight / imageHeight);
  final dispScale = containScale * targetScale;

  final dx = faceCenterX - imageWidth / 2;
  final dy = faceCenterY - imageHeight / 2;
  final shiftX = -dx * dispScale;
  final shiftY = -dy * dispScale;

  final panDenomX = (targetScale - 1) / 2 * drawWidth;
  final panDenomY = (targetScale - 1) / 2 * drawHeight;
  final panX = panDenomX == 0 ? 0.0 : shiftX / panDenomX;
  final panY = panDenomY == 0 ? 0.0 : shiftY / panDenomY;

  return CollageCellTransform(scale: targetScale, panX: panX, panY: panY);
}

/// Source crop rect that fills [destAspect] without distorting the image
/// (cover fit — crops the longer axis, same as `BoxFit.cover`), then
/// optionally zooms in by [zoom] (>=1) and pans by [panX]/[panY]. Panning
/// is intentionally unbounded — see the comment at its use below — so
/// large values can push the crop outside the base cover rect.
/// Pure math, exposed (no leading `_`) so it's unit-testable without
/// decoding images.
ui.Rect coverFitSrcRect({
  required double imageWidth,
  required double imageHeight,
  required double destAspect,
  double zoom = 1.0,
  double panX = 0.0,
  double panY = 0.0,
}) {
  late final ui.Rect base;
  final srcAspect = imageWidth / imageHeight;
  if (srcAspect > destAspect) {
    // Image is wider than the cell — crop left/right.
    final cropWidth = imageHeight * destAspect;
    final x = (imageWidth - cropWidth) / 2;
    base = ui.Rect.fromLTWH(x, 0, cropWidth, imageHeight);
  } else {
    // Image is taller than the cell — crop top/bottom.
    final cropHeight = imageWidth / destAspect;
    final y = (imageHeight - cropHeight) / 2;
    base = ui.Rect.fromLTWH(0, y, imageWidth, cropHeight);
  }

  final z = zoom < 1.0 ? 1.0 : zoom;
  if (z == 1.0) return base;

  final zoomedWidth = base.width / z;
  final zoomedHeight = base.height / z;
  final marginX = base.width - zoomedWidth;
  final marginY = base.height - zoomedHeight;
  final centerX = base.left + base.width / 2;
  final centerY = base.top + base.height / 2;
  // panX/panY are deliberately NOT clamped to ±1 here — that was the exact
  // "crop still fully covers the cell" boundary, which made dragging feel
  // like it hit a wall. Past that point the crop can go outside the
  // source image; `drawImageRect` simply doesn't paint the part of the
  // destination rect that maps outside the image (looks like the photo
  // sliding off, not a crash/distortion) — the explicit tradeoff for
  // unrestricted drag.
  final x = centerX - zoomedWidth / 2 + panX * (marginX / 2);
  final y = centerY - zoomedHeight / 2 + panY * (marginY / 2);
  return ui.Rect.fromLTWH(x, y, zoomedWidth, zoomedHeight);
}
