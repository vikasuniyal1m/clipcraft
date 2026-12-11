// Composites a [PhotoProject] (base image + crop/rotate/canvas/frame/doodle
// + filter + text/sticker layers) into PNG/JPG using dart:ui, reusing
// the same overlay rasterizers the video exporter uses for text/sticker
// PNGs, and the same cover-fit crop math as the collage exporter.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../../export/utils/text_layer_rasterizer.dart';
import '../../projects/models/filter_catalog.dart';
import '../models/photo_export_options.dart';
import '../models/photo_project.dart';
import 'photo_compositor.dart';

/// Renders [project] and returns a temp file path (PNG or JPG).
Future<String> exportPhotoProject(
  PhotoProject project, {
  PhotoExportOptions options = const PhotoExportOptions(),
}) async {
  final sourceBytes = await File(project.renderImagePath).readAsBytes();
  final sourceCodec = await ui.instantiateImageCodec(sourceBytes);
  final sourceFrame = await sourceCodec.getNextFrame();
  final sourceImage = sourceFrame.image;

  final layout = computePhotoLayout(
    project,
    sourceImage.width.toDouble(),
    sourceImage.height.toDouble(),
  );
  var width = layout.canvasWidth.round();
  var height = layout.canvasHeight.round();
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

  ui.Image? customBg;
  final bgPath = project.backgroundImagePath;
  if (bgPath != null) {
    try {
      final bgBytes = await File(bgPath).readAsBytes();
      final bgCodec = await ui.instantiateImageCodec(bgBytes);
      final bgFrame = await bgCodec.getNextFrame();
      customBg = bgFrame.image;
    } catch (_) {
      customBg = null;
    }
  }

  paintPhotoBase(
    canvas: canvas,
    image: sourceImage,
    project: project,
    layout: layout,
    filterPaint: filterPaint,
    customBackground: customBg,
  );
  customBg?.dispose();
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
  var finalImage = await picture.toImage(width, height);
  picture.dispose();

  final aspect = options.targetAspect;
  if (aspect != null) {
    final reframed = await _reframeToAspect(finalImage, aspect);
    finalImage.dispose();
    finalImage = reframed;
    width = finalImage.width;
    height = finalImage.height;
  }

  final byteData = await finalImage.toByteData(format: ui.ImageByteFormat.png);
  finalImage.dispose();

  if (byteData == null) {
    throw StateError('Failed to encode exported photo.');
  }

  final pngBytes = byteData.buffer.asUint8List();
  final dir = await getTemporaryDirectory();
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final outPath =
      '${dir.path}/clipkit_photo_$stamp.${options.fileExtension}';

  if (options.format == PhotoExportFormat.png) {
    await File(outPath).writeAsBytes(pngBytes);
  } else {
    final decoded = img.decodePng(pngBytes);
    if (decoded == null) {
      throw StateError('Failed to convert export.');
    }
    final quality = options.jpgQuality.clamp(40, 100);
    final bytes = options.format == PhotoExportFormat.webp
        ? img.encodeWebP(decoded, quality: quality)
        : img.encodeJpg(decoded.convert(numChannels: 3), quality: quality);
    await File(outPath).writeAsBytes(bytes);
  }
  return outPath;
}

/// Cover-fits [source] into [aspect] (width/height), trimming overflow.
Future<ui.Image> _reframeToAspect(ui.Image source, double aspect) async {
  final srcW = source.width.toDouble();
  final srcH = source.height.toDouble();
  final srcAspect = srcW / srcH;
  late final double outW;
  late final double outH;
  if (srcAspect > aspect) {
    outH = srcH;
    outW = srcH * aspect;
  } else {
    outW = srcW;
    outH = srcW / aspect;
  }
  final width = outW.round().clamp(1, 8192);
  final height = outH.round().clamp(1, 8192);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(
    recorder,
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
  );
  final src = ui.Rect.fromCenter(
    center: ui.Offset(srcW / 2, srcH / 2),
    width: outW,
    height: outH,
  );
  canvas.drawImageRect(
    source,
    src,
    ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.high,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  return image;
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
