// Sky replacement: ML Kit has no on-device sky segmentation, so this uses
// a per-pixel color heuristic (blue-dominant or bright/low-saturation,
// weighted toward the top of the frame) to build a sky mask, then
// composites a procedural gradient over just that region.

import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';

enum SkyPreset { blueSky, sunset, dramatic }

class NoSkyDetectedException implements Exception {
  @override
  String toString() => 'Could not detect sky in this photo.';
}

List<ui.Color> _presetColors(SkyPreset preset) {
  switch (preset) {
    case SkyPreset.blueSky:
      return const [ui.Color(0xFF1E88E5), ui.Color(0xFFBBDEFB)];
    case SkyPreset.sunset:
      return const [ui.Color(0xFFFF7043), ui.Color(0xFFFFE0B2)];
    case SkyPreset.dramatic:
      return const [ui.Color(0xFF263238), ui.Color(0xFF78909C)];
  }
}

(Uint8List, int) _buildSkyMask(Uint8List pixels, int width, int height) {
  final maskRgba = Uint8List(width * height * 4);
  var skyPixelCount = 0;
  for (var y = 0; y < height; y++) {
    final verticalBias = 1.0 - (y / height);
    for (var x = 0; x < width; x++) {
      final o = (y * width + x) * 4;
      final r = pixels[o] / 255.0;
      final g = pixels[o + 1] / 255.0;
      final b = pixels[o + 2] / 255.0;
      final maxC = math.max(r, math.max(g, b));
      final minC = math.min(r, math.min(g, b));
      final sat = maxC == 0 ? 0.0 : (maxC - minC) / maxC;
      final bright = (r + g + b) / 3;
      final blueDominant = b > r + 0.03 && b > g * 0.95 && bright > 0.35;
      final whiteish = bright > 0.75 && sat < 0.25;
      final skyLikeness = (blueDominant || whiteish) ? 1.0 : 0.0;
      final score = (skyLikeness * (0.4 + 0.6 * verticalBias)).clamp(0.0, 1.0);
      final alpha = (score * 255).round();
      maskRgba[o] = 255;
      maskRgba[o + 1] = 255;
      maskRgba[o + 2] = 255;
      maskRgba[o + 3] = alpha;
      if (alpha > 128) skyPixelCount++;
    }
  }
  return (maskRgba, skyPixelCount);
}

Future<String> replaceSky({
  required String sourcePath,
  required SkyPreset preset,
}) async {
  final bytes = await File(sourcePath).readAsBytes();
  final codec = await ui.instantiateImageCodec(bytes);
  final frame = await codec.getNextFrame();
  final image = frame.image;
  final width = image.width;
  final height = image.height;

  final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (byteData == null) throw NoSkyDetectedException();
  final pixels = byteData.buffer.asUint8List();

  // Millions of pixels: keep the per-pixel loop off the UI isolate.
  final (maskRgba, skyPixelCount) = await Isolate.run(
    () => _buildSkyMask(pixels, width, height),
  );
  if (skyPixelCount < width * height * 0.03) {
    throw NoSkyDetectedException();
  }

  final maskCompleter = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    maskRgba,
    width,
    height,
    ui.PixelFormat.rgba8888,
    maskCompleter.complete,
  );
  final maskImage = await maskCompleter.future;

  final rect = ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder, rect);

  final shader = ui.Gradient.linear(
    const ui.Offset(0, 0),
    ui.Offset(0, height.toDouble()),
    _presetColors(preset),
  );
  canvas.drawRect(rect, ui.Paint()..shader = shader);

  canvas.saveLayer(rect, ui.Paint());
  canvas.drawImage(image, ui.Offset.zero, ui.Paint());
  canvas.drawImage(
    maskImage,
    ui.Offset.zero,
    ui.Paint()..blendMode = ui.BlendMode.dstOut,
  );
  canvas.restore();

  image.dispose();
  maskImage.dispose();

  final picture = recorder.endRecording();
  final finalImage = await picture.toImage(width, height);
  final pngData = await finalImage.toByteData(format: ui.ImageByteFormat.png);
  finalImage.dispose();
  picture.dispose();
  if (pngData == null) throw StateError('Failed to encode sky replacement.');

  final dir = await getTemporaryDirectory();
  final outPath =
      '${dir.path}/clipkit_sky_${preset.name}_${DateTime.now().millisecondsSinceEpoch}.png';
  await File(outPath).writeAsBytes(pngData.buffer.asUint8List());
  return outPath;
}
