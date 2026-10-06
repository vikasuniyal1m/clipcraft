// Composites an [AiBlendProject] into a single PNG — draws the base photo
// full-cover, then the second photo on top with a linear-gradient alpha
// mask (via saveLayer + BlendMode.dstIn) so it fades in across the
// feathered transition zone instead of a hard cut.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';

import '../models/ai_blend_project.dart';

const _kBlendCanvasSide = 1600.0;

/// Renders [project] to a PNG file and returns its path.
Future<String> exportAiBlendProject(AiBlendProject project) async {
  const width = _kBlendCanvasSide;
  const height = _kBlendCanvasSide;
  const canvasRect = ui.Rect.fromLTWH(0, 0, width, height);

  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, canvasRect);

  final baseBytes = await File(project.imagePaths[0]!).readAsBytes();
  final baseCodec = await ui.instantiateImageCodec(baseBytes);
  final baseImage = (await baseCodec.getNextFrame()).image;
  canvas.drawImageRect(
    baseImage,
    _coverSrcRect(baseImage, width / height),
    canvasRect,
    ui.Paint(),
  );
  baseImage.dispose();

  final topBytes = await File(project.imagePaths[1]!).readAsBytes();
  final topCodec = await ui.instantiateImageCodec(topBytes);
  final topImage = (await topCodec.getNextFrame()).image;

  final horizontal = project.direction == BlendDirection.horizontal;
  final mainSide = horizontal ? width : height;
  final featherWidth = project.feather * mainSide;
  final center = mainSide / 2;
  final start = center - featherWidth / 2;
  final end = center + featherWidth / 2;

  canvas.saveLayer(canvasRect, ui.Paint());
  canvas.drawImageRect(
    topImage,
    _coverSrcRect(topImage, width / height),
    canvasRect,
    ui.Paint(),
  );
  final gradient = ui.Gradient.linear(
    horizontal ? ui.Offset(start, 0) : ui.Offset(0, start),
    horizontal ? ui.Offset(end, 0) : ui.Offset(0, end),
    [const ui.Color(0x00000000), const ui.Color(0xFF000000)],
  );
  canvas.drawRect(
    canvasRect,
    ui.Paint()
      ..shader = gradient
      ..blendMode = ui.BlendMode.dstIn,
  );
  canvas.restore();
  topImage.dispose();

  final picture = recorder.endRecording();
  final finalImage = await picture.toImage(width.round(), height.round());
  final byteData = await finalImage.toByteData(format: ui.ImageByteFormat.png);
  finalImage.dispose();
  picture.dispose();

  if (byteData == null) {
    throw StateError('Failed to encode the AI blend to PNG.');
  }

  final dir = await getTemporaryDirectory();
  final outPath = '${dir.path}/clipkit_aiblend_${DateTime.now().millisecondsSinceEpoch}.png';
  final file = File(outPath);
  await file.writeAsBytes(byteData.buffer.asUint8List());
  return outPath;
}

ui.Rect _coverSrcRect(ui.Image image, double destAspect) {
  final srcAspect = image.width / image.height;
  if (srcAspect > destAspect) {
    final cropWidth = image.height * destAspect;
    final x = (image.width - cropWidth) / 2;
    return ui.Rect.fromLTWH(x, 0, cropWidth, image.height.toDouble());
  }
  final cropHeight = image.width / destAspect;
  final y = (image.height - cropHeight) / 2;
  return ui.Rect.fromLTWH(0, y, image.width.toDouble(), cropHeight);
}
