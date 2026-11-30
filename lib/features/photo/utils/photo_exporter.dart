// Composites a [PhotoProject] (base image + crop/rotate/canvas/frame/doodle
// + filter + text/sticker layers) into a single PNG using dart:ui, reusing
// the same overlay rasterizers the video exporter uses for text/sticker
// PNGs, and the same cover-fit crop math as the collage exporter.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';

import '../../export/utils/text_layer_rasterizer.dart';
import '../../projects/models/filter_catalog.dart';
import '../models/photo_project.dart';
import 'photo_compositor.dart';

/// Renders [project] to a PNG file and returns its path.
Future<String> exportPhotoProject(PhotoProject project) async {
  final sourceBytes = await File(project.renderImagePath).readAsBytes();
  final sourceCodec = await ui.instantiateImageCodec(sourceBytes);
  final sourceFrame = await sourceCodec.getNextFrame();
  final sourceImage = sourceFrame.image;

  final layout = computePhotoLayout(
    project,
    sourceImage.width.toDouble(),
    sourceImage.height.toDouble(),
  );
  final width = layout.canvasWidth.round();
  final height = layout.canvasHeight.round();
  final canvasRect = ui.Rect.fromLTWH(
    0,
    0,
    width.toDouble(),
    height.toDouble(),
  );

  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, canvasRect);

  final look = project.filter.toPreviewLook(
    filterPresetName: FilterCatalog.presetNameForId(project.filter.filterId),
  );
  final filterPaint = ui.Paint()
    ..colorFilter = ui.ColorFilter.matrix(look.colorMatrix());

  paintPhotoBase(
    canvas: canvas,
    image: sourceImage,
    project: project,
    layout: layout,
    filterPaint: filterPaint,
  );
  sourceImage.dispose();

  for (final sticker in project.stickerLayers) {
    final overlay = sticker.isEmoji
        ? await rasterizeEmojiSticker(
            layer: sticker,
            outputWidth: width,
            outputHeight: height,
          )
        : sticker.isLottie
            ? await rasterizeLottieSticker(
                layer: sticker,
                outputWidth: width,
                outputHeight: height,
              )
            : await rasterizeImageSticker(
                layer: sticker,
                outputWidth: width,
                outputHeight: height,
                allowAnimatedFirstFrame: true,
              );
    if (overlay == null) continue;
    await _drawOverlay(
      canvas: canvas,
      overlay: overlay,
      x: sticker.x,
      y: sticker.y,
      rotationDegrees: sticker.rotation,
      canvasWidth: width,
      canvasHeight: height,
    );
  }

  for (final text in project.textLayers) {
    final overlay = await rasterizeTextLayer(
      layer: text,
      outputWidth: width,
      outputHeight: height,
      canvasWidth: width,
      canvasHeight: height,
    );
    if (overlay == null) continue;
    await _drawOverlay(
      canvas: canvas,
      overlay: overlay,
      x: text.x,
      y: text.y,
      rotationDegrees: text.rotation,
      canvasWidth: width,
      canvasHeight: height,
    );
  }

  final picture = recorder.endRecording();
  final finalImage = await picture.toImage(width, height);
  final byteData = await finalImage.toByteData(format: ui.ImageByteFormat.png);
  finalImage.dispose();
  picture.dispose();

  if (byteData == null) {
    throw StateError('Failed to encode exported photo to PNG.');
  }

  final dir = await getTemporaryDirectory();
  final outPath =
      '${dir.path}/clipkit_photo_${DateTime.now().millisecondsSinceEpoch}.png';
  final file = File(outPath);
  await file.writeAsBytes(byteData.buffer.asUint8List());
  return outPath;
}

/// Draws a rasterized overlay centered at normalized ([x],[y]) in -1..1
/// space (matches [TextLayer]/[StickerLayer] position convention used by
/// the video export pipeline).
Future<void> _drawOverlay({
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
