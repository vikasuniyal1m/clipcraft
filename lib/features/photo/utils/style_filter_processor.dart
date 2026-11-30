// "Style transfer" look-alikes (cartoon / sketch / oil painting) via
// classic per-pixel image processing — color quantization + simple edge
// detection — instead of an on-device TFLite style-transfer model, which
// would need bundling a multi-MB model file. Same visual promise, no new
// native dependency.

import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path_provider/path_provider.dart';

enum StyleFilterMode { none, cartoon, sketch, oilPainting }

int _luminance(int r, int g, int b) => (0.299 * r + 0.587 * g + 0.114 * b).round();

int _quantize(int value, int levels) {
  final step = 255 / (levels - 1);
  return ((value / step).round() * step).clamp(0, 255).round();
}

void _applyCartoon(Uint8List src, Uint8List out, int w, int h) {
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      var r = _quantize(src[i], 6);
      var g = _quantize(src[i + 1], 6);
      var b = _quantize(src[i + 2], 6);
      if (x < w - 1 && y < h - 1) {
        final j = (y * w + x + 1) * 4;
        final k = ((y + 1) * w + x) * 4;
        final lumC = _luminance(src[i], src[i + 1], src[i + 2]);
        final lumR = _luminance(src[j], src[j + 1], src[j + 2]);
        final lumD = _luminance(src[k], src[k + 1], src[k + 2]);
        if ((lumC - lumR).abs() > 28 || (lumC - lumD).abs() > 28) {
          r = (r * 0.3).round();
          g = (g * 0.3).round();
          b = (b * 0.3).round();
        }
      }
      out[i] = r;
      out[i + 1] = g;
      out[i + 2] = b;
      out[i + 3] = src[i + 3];
    }
  }
}

void _applySketch(Uint8List src, Uint8List out, int w, int h) {
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      final lum = _luminance(src[i], src[i + 1], src[i + 2]);
      var edge = 0;
      if (x < w - 1 && y < h - 1) {
        final j = (y * w + x + 1) * 4;
        final k = ((y + 1) * w + x) * 4;
        final lumR = _luminance(src[j], src[j + 1], src[j + 2]);
        final lumD = _luminance(src[k], src[k + 1], src[k + 2]);
        edge = (lum - lumR).abs() + (lum - lumD).abs();
      }
      final pencil = (255 - (edge * 2).clamp(0, 255)).round();
      out[i] = pencil;
      out[i + 1] = pencil;
      out[i + 2] = pencil;
      out[i + 3] = src[i + 3];
    }
  }
}

void _applyOilPainting(Uint8List src, Uint8List out, int w, int h) {
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      var sr = 0, sg = 0, sb = 0, n = 0;
      for (var dy = -1; dy <= 1; dy++) {
        final ny = y + dy;
        if (ny < 0 || ny >= h) continue;
        for (var dx = -1; dx <= 1; dx++) {
          final nx = x + dx;
          if (nx < 0 || nx >= w) continue;
          final j = (ny * w + nx) * 4;
          sr += src[j];
          sg += src[j + 1];
          sb += src[j + 2];
          n++;
        }
      }
      out[i] = _quantize((sr / n).round(), 8);
      out[i + 1] = _quantize((sg / n).round(), 8);
      out[i + 2] = _quantize((sb / n).round(), 8);
      out[i + 3] = src[i + 3];
    }
  }
}

class StyleFilterProcessor {
  StyleFilterProcessor._();

  static Future<String> bake({
    required String sourcePath,
    required StyleFilterMode mode,
  }) async {
    assert(mode != StyleFilterMode.none);
    final bytes = await File(sourcePath).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final width = image.width;
    final height = image.height;
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (byteData == null) throw StateError('Could not read photo pixels.');
    final src = byteData.buffer.asUint8List();

    // Millions of pixels: run the per-pixel pass off the UI isolate.
    final out = await Isolate.run(() {
      final result = Uint8List(src.length);
      switch (mode) {
        case StyleFilterMode.cartoon:
          _applyCartoon(src, result, width, height);
        case StyleFilterMode.sketch:
          _applySketch(src, result, width, height);
        case StyleFilterMode.oilPainting:
          _applyOilPainting(src, result, width, height);
        case StyleFilterMode.none:
          break;
      }
      return result;
    });

    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      out,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    final resultImage = await completer.future;
    final pngData = await resultImage.toByteData(format: ui.ImageByteFormat.png);
    resultImage.dispose();
    if (pngData == null) throw StateError('Failed to encode styled photo.');

    final dir = await getTemporaryDirectory();
    final outPath =
        '${dir.path}/clipkit_style_${mode.name}_${DateTime.now().millisecondsSinceEpoch}.png';
    await File(outPath).writeAsBytes(pngData.buffer.asUint8List());
    return outPath;
  }
}
