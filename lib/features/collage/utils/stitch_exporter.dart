// Composites a [StitchProject] into a single PNG — each image is scaled to
// a common width (vertical stitch) or common height (horizontal stitch),
// keeping its own aspect ratio, then drawn one after another with
// [StitchProject.spacing] between them.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';

import '../models/stitch_project.dart';

/// Common cross-axis size (width for vertical, height for horizontal).
const _kStitchCrossSide = 1080.0;

/// Renders [project] to a PNG file and returns its path.
Future<String> exportStitchProject(StitchProject project) async {
  final vertical = project.direction == StitchDirection.vertical;
  final images = <ui.Image>[];
  for (final path in project.imagePaths) {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    images.add(frame.image);
  }

  final sizes = <double>[]; // main-axis extent per image, at common cross side
  for (final image in images) {
    final aspect = image.width / image.height; // w/h
    sizes.add(vertical ? _kStitchCrossSide / aspect : _kStitchCrossSide * aspect);
  }

  final totalMain = sizes.fold<double>(0, (a, b) => a + b) +
      project.spacing * (images.length - 1).clamp(0, images.length);
  final width = vertical ? _kStitchCrossSide : totalMain;
  final height = vertical ? totalMain : _kStitchCrossSide;

  final canvasRect = ui.Rect.fromLTWH(0, 0, width, height);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, canvasRect);
  canvas.drawRect(canvasRect, ui.Paint()..color = ui.Color(project.backgroundColor));

  var offset = 0.0;
  for (var i = 0; i < images.length; i++) {
    final image = images[i];
    final mainSize = sizes[i];
    final rect = vertical
        ? ui.Rect.fromLTWH(0, offset, width, mainSize)
        : ui.Rect.fromLTWH(offset, 0, mainSize, height);
    canvas.drawImageRect(
      image,
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      rect,
      ui.Paint(),
    );
    offset += mainSize + project.spacing;
    image.dispose();
  }

  final picture = recorder.endRecording();
  final finalImage = await picture.toImage(width.round(), height.round());
  final byteData = await finalImage.toByteData(format: ui.ImageByteFormat.png);
  finalImage.dispose();
  picture.dispose();

  if (byteData == null) {
    throw StateError('Failed to encode the stitched collage to PNG.');
  }

  final dir = await getTemporaryDirectory();
  final outPath = '${dir.path}/clipkit_stitch_${DateTime.now().millisecondsSinceEpoch}.png';
  final file = File(outPath);
  await file.writeAsBytes(byteData.buffer.asUint8List());
  return outPath;
}
