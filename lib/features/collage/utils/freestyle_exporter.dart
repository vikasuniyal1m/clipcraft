// Composites a [FreestyleProject] into a single PNG using dart:ui — same
// approach as `collage_exporter.dart`, but each item is drawn centered at
// its own normalized position/rotation/size (BoxFit.contain, no cropping)
// instead of into a fixed grid cell.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';

import '../models/freestyle_project.dart';

const _kFreestyleCanvasLongSide = 1600.0;

/// Renders [project] to a PNG file and returns its path.
Future<String> exportFreestyleProject(FreestyleProject project) async {
  final ratio = project.canvasRatio <= 0 ? 1.0 : project.canvasRatio;
  final width = ratio >= 1 ? _kFreestyleCanvasLongSide : _kFreestyleCanvasLongSide * ratio;
  final height = ratio >= 1 ? _kFreestyleCanvasLongSide / ratio : _kFreestyleCanvasLongSide;
  final minSide = width < height ? width : height;

  final canvasRect = ui.Rect.fromLTWH(0, 0, width, height);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, canvasRect);

  canvas.drawRect(canvasRect, ui.Paint()..color = ui.Color(project.backgroundColor));

  final sorted = [...project.items]..sort((a, b) => a.zIndex.compareTo(b.zIndex));
  for (final item in sorted) {
    final bytes = await File(item.imagePath).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;

    final box = item.sizeFraction * minSide;
    final aspect = image.width / image.height;
    final destW = aspect >= 1 ? box : box * aspect;
    final destH = aspect >= 1 ? box / aspect : box;

    canvas.save();
    canvas.translate(item.cx * width, item.cy * height);
    canvas.rotate(item.rotation);
    final localRect = ui.Rect.fromCenter(center: ui.Offset.zero, width: destW, height: destH);
    canvas.drawImageRect(
      image,
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      localRect,
      ui.Paint(),
    );
    canvas.restore();
    image.dispose();
  }

  final picture = recorder.endRecording();
  final finalImage = await picture.toImage(width.round(), height.round());
  final byteData = await finalImage.toByteData(format: ui.ImageByteFormat.png);
  finalImage.dispose();
  picture.dispose();

  if (byteData == null) {
    throw StateError('Failed to encode the freestyle collage to PNG.');
  }

  final dir = await getTemporaryDirectory();
  final outPath = '${dir.path}/clipkit_freestyle_${DateTime.now().millisecondsSinceEpoch}.png';
  final file = File(outPath);
  await file.writeAsBytes(byteData.buffer.asUint8List());
  return outPath;
}
