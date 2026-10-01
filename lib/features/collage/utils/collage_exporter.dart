// Composites a [CollageProject] into a single PNG using dart:ui — same
// proven approach as `photo_exporter.dart` (no FFmpeg, no filter_complex
// risk; each cell's image is just drawn into its rect with a cover-fit
// crop, rotated/flipped/rounded as the user set).

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';

import '../models/collage_project.dart';

/// Output canvas long edge in pixels; the short edge follows [canvasRatio].
const _kCollageCanvasLongSide = 1600.0;

/// Renders [project] to a PNG file and returns its path.
Future<String> exportCollageProject(CollageProject project) async {
  final ratio = project.canvasRatio <= 0 ? 1.0 : project.canvasRatio;
  final width = ratio >= 1 ? _kCollageCanvasLongSide : _kCollageCanvasLongSide * ratio;
  final height = ratio >= 1 ? _kCollageCanvasLongSide / ratio : _kCollageCanvasLongSide;

  final canvasRect = ui.Rect.fromLTWH(0, 0, width, height);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, canvasRect);

  // Background shows through the inter-cell spacing.
  canvas.drawRect(
    canvasRect,
    ui.Paint()..color = ui.Color(project.backgroundColor),
  );

  final half = project.spacing / 2;
  for (var i = 0; i < project.layout.cells.length; i++) {
    final path = project.imagePaths[i];
    if (path == null) continue;
    final cell = project.layout.cells[i];
    final rect = ui.Rect.fromLTWH(
      cell.x * width,
      cell.y * height,
      cell.width * width,
      cell.height * height,
    ).deflate(half);
    if (rect.width <= 0 || rect.height <= 0) continue;

    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;

    final transform = project.transforms[i];
    final odd = transform.quarterTurns.isOdd;
    // When rotated 90°/270°, the content's local width/height swap relative
    // to the cell rect — compute the crop against that swapped aspect so
    // the rotated image still exactly fills the cell.
    final drawWidth = odd ? rect.height : rect.width;
    final drawHeight = odd ? rect.width : rect.height;

    final srcRect = coverFitSrcRect(
      imageWidth: image.width.toDouble(),
      imageHeight: image.height.toDouble(),
      destAspect: drawWidth / drawHeight,
      zoom: transform.scale,
      panX: transform.panX,
      panY: transform.panY,
    );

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
    final localRect = ui.Rect.fromCenter(
      center: ui.Offset.zero,
      width: drawWidth,
      height: drawHeight,
    );
    canvas.drawImageRect(image, srcRect, localRect, ui.Paint());
    canvas.restore();
    image.dispose();
  }

  final picture = recorder.endRecording();
  final finalImage = await picture.toImage(width.round(), height.round());
  final byteData =
      await finalImage.toByteData(format: ui.ImageByteFormat.png);
  finalImage.dispose();
  picture.dispose();

  if (byteData == null) {
    throw StateError('Failed to encode the collage to PNG.');
  }

  final dir = await getTemporaryDirectory();
  final outPath =
      '${dir.path}/clipkit_collage_${DateTime.now().millisecondsSinceEpoch}.png';
  final file = File(outPath);
  await file.writeAsBytes(byteData.buffer.asUint8List());
  return outPath;
}

/// Source crop rect that fills [destAspect] without distorting the image
/// (cover fit — crops the longer axis, same as `BoxFit.cover`), then
/// optionally zooms in by [zoom] (>=1) and pans within the resulting slack
/// by [panX]/[panY] (-1…1). The panned+zoomed rect always stays fully
/// inside the base cover rect, so it can never sample outside the image.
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
  final x = centerX - zoomedWidth / 2 + panX.clamp(-1.0, 1.0) * (marginX / 2);
  final y = centerY - zoomedHeight / 2 + panY.clamp(-1.0, 1.0) * (marginY / 2);
  return ui.Rect.fromLTWH(x, y, zoomedWidth, zoomedHeight);
}
