// Composites a [StitchProject] into a single PNG — each image is scaled to
// a common width (vertical stitch) or common height (horizontal stitch) at
// its own natural aspect ratio, then drawn one after another with
// [StitchProject.spacing] between them and [StitchProject.outerMargin]
// around the whole strip. Each item's own [CollageCellTransform] (pan/zoom/
// rotate/flip) and filter preset are applied the same way the grid
// collage's own per-cell crop does, so Save matches exactly what's shown
// live.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';

import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/filter_catalog.dart';
import '../models/collage_project.dart' show CollageCellTransform;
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

  // main-axis extent per image, at common cross side, scale 1.0 (the
  // transform's own zoom only changes what's SAMPLED inside this box, per
  // item, never the box's own size — same convention as the grid
  // collage's per-cell transform).
  final sizes = <double>[];
  for (final image in images) {
    final aspect = image.width / image.height; // w/h
    sizes.add(
      vertical ? _kStitchCrossSide / aspect : _kStitchCrossSide * aspect,
    );
  }

  final margin = project.outerMargin;
  final totalMain =
      sizes.fold<double>(0, (a, b) => a + b) +
      project.spacing * (images.length - 1).clamp(0, images.length) +
      margin * 2;
  final crossTotal = _kStitchCrossSide + margin * 2;
  final width = vertical ? crossTotal : totalMain;
  final height = vertical ? totalMain : crossTotal;

  final canvasRect = ui.Rect.fromLTWH(0, 0, width, height);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, canvasRect);

  switch (project.backgroundMode) {
    case StitchBackgroundMode.solid:
      canvas.drawRect(
        canvasRect,
        ui.Paint()..color = ui.Color(project.backgroundColor),
      );
    case StitchBackgroundMode.gradient:
      canvas.drawRect(
        canvasRect,
        ui.Paint()
          ..shader = ui.Gradient.linear(
            canvasRect.topLeft,
            canvasRect.bottomRight,
            [
              ui.Color(project.gradientColors[0]),
              ui.Color(project.gradientColors[1]),
            ],
          ),
      );
    case StitchBackgroundMode.blur:
      // Full-bleed, heavily blurred first image as a decorative backdrop
      // behind the margin/spacing gaps — same "blurred background fill"
      // effect short-form video apps use behind a letterboxed clip.
      if (images.isNotEmpty) {
        canvas.saveLayer(canvasRect, ui.Paint());
        canvas.drawImageRect(
          images.first,
          ui.Rect.fromLTWH(
            0,
            0,
            images.first.width.toDouble(),
            images.first.height.toDouble(),
          ),
          canvasRect,
          ui.Paint()
            ..imageFilter = ui.ImageFilter.blur(sigmaX: 40, sigmaY: 40)
            ..colorFilter = const ui.ColorFilter.mode(
              ui.Color(0x55000000),
              ui.BlendMode.darken,
            ),
        );
        canvas.restore();
      } else {
        canvas.drawRect(
          canvasRect,
          ui.Paint()..color = ui.Color(project.backgroundColor),
        );
      }
  }

  var offset = margin;
  for (var i = 0; i < images.length; i++) {
    final image = images[i];
    final mainSize = sizes[i];
    final rect = vertical
        ? ui.Rect.fromLTWH(margin, offset, _kStitchCrossSide, mainSize)
        : ui.Rect.fromLTWH(offset, margin, mainSize, _kStitchCrossSide);

    final transform = i < project.transforms.length
        ? project.transforms[i]
        : CollageCellTransform.identity;

    canvas.save();
    canvas.clipRect(rect);
    final filterId = i < project.filterIds.length ? project.filterIds[i] : null;
    if (filterId != null) {
      final look = ClipFilterState(filterId: filterId).toPreviewLook(
        filterPresetName: FilterCatalog.presetNameForId(filterId),
      );
      canvas.saveLayer(
        rect,
        ui.Paint()..colorFilter = ui.ColorFilter.matrix(look.colorMatrix()),
      );
    }

    final odd = transform.quarterTurns.isOdd;
    final drawWidth = odd ? rect.height : rect.width;
    final drawHeight = odd ? rect.width : rect.height;
    final containScale = math.min(
      drawWidth / image.width,
      drawHeight / image.height,
    );
    final dispScale = containScale * transform.scale;
    final dispWidth = image.width * dispScale;
    final dispHeight = image.height * dispScale;
    final shiftX = transform.panX * (transform.scale - 1) / 2 * drawWidth;
    final shiftY = transform.panY * (transform.scale - 1) / 2 * drawHeight;

    canvas.translate(rect.center.dx, rect.center.dy);
    if (transform.quarterTurns != 0) {
      canvas.rotate(transform.quarterTurns * math.pi / 2);
    }
    canvas.scale(transform.flipH ? -1.0 : 1.0, transform.flipV ? -1.0 : 1.0);
    canvas.drawImageRect(
      image,
      ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      ui.Rect.fromCenter(
        center: ui.Offset(shiftX, shiftY),
        width: dispWidth,
        height: dispHeight,
      ),
      ui.Paint(),
    );
    if (filterId != null) canvas.restore();
    canvas.restore();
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
  final outPath =
      '${dir.path}/clipkit_stitch_${DateTime.now().millisecondsSinceEpoch}.png';
  final file = File(outPath);
  await file.writeAsBytes(byteData.buffer.asUint8List());
  return outPath;
}
