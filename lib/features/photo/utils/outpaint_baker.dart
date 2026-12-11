// Edge-reflect + blur outpaint — expands canvas and bakes a new PNG.

import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

/// Expands [sourcePath] by [padFraction] of the short side, filling margins
/// with mirrored edge pixels + blur (local "outpaint", no cloud model).
Future<String> bakeOutpaintExpand({
  required String sourcePath,
  double padFraction = 0.18,
}) async {
  final bytes = await File(sourcePath).readAsBytes();
  final src = img.decodeImage(bytes);
  if (src == null) throw StateError('Could not decode image for outpaint.');
  final base = src.convert(numChannels: 4);
  final pad = math.max(8, (math.min(base.width, base.height) * padFraction).round());
  final outW = base.width + pad * 2;
  final outH = base.height + pad * 2;
  final out = img.Image(width: outW, height: outH, numChannels: 4);

  // Mirror-fill margins.
  for (var y = 0; y < outH; y++) {
    for (var x = 0; x < outW; x++) {
      final sx = _mirrorIndex(x - pad, base.width);
      final sy = _mirrorIndex(y - pad, base.height);
      out.setPixel(x, y, base.getPixel(sx, sy));
    }
  }

  // Soft blur on the padded ring only (keep center sharp).
  final blurred = img.gaussianBlur(img.Image.from(out), radius: 6);
  for (var y = 0; y < outH; y++) {
    for (var x = 0; x < outW; x++) {
      final inCore = x >= pad &&
          y >= pad &&
          x < pad + base.width &&
          y < pad + base.height;
      if (inCore) continue;
      out.setPixel(x, y, blurred.getPixel(x, y));
    }
  }

  // Paste sharp original centered.
  img.compositeImage(out, base, dstX: pad, dstY: pad);

  final dir = await getTemporaryDirectory();
  final path =
      '${dir.path}/clipkit_outpaint_${DateTime.now().millisecondsSinceEpoch}.png';
  await File(path).writeAsBytes(img.encodePng(out));
  return path;
}

int _mirrorIndex(int i, int size) {
  if (size <= 1) return 0;
  var x = i;
  while (x < 0 || x >= size) {
    if (x < 0) {
      x = -x - 1;
    } else {
      x = 2 * size - x - 1;
    }
  }
  return x.clamp(0, size - 1);
}
