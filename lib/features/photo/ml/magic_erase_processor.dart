// Local Magic Erase — brush-mask → neighborhood heal (no cloud inpaint key).
// Bakes a new PNG; photo editor swaps [PhotoProject.imagePath] to the result.

import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../models/doodle_stroke.dart';

/// Cap working bitmap dimension to avoid 48MP OOMs and excessive heal passes.
const int _kMaxMagicEraseDimension = 2048;

/// Content-aware heal for brushed regions on a still photo.
abstract final class MagicEraseProcessor {
  /// Paints [strokes] as a mask (normalized 0..1 coords) and fills those
  /// pixels from surrounding unmasked neighbors off the UI isolate.
  /// Returns a new PNG path.
  static Future<String> process({
    required String sourcePath,
    required List<DoodleStroke> strokes,
  }) async {
    if (strokes.isEmpty) {
      throw StateError('Paint something to erase first.');
    }

    final bytes = await File(sourcePath).readAsBytes();
    final strokePayloads = [
      for (final s in strokes)
        (
          strokeWidth: s.strokeWidth,
          points: [for (final p in s.points) (x: p.x, y: p.y)],
        ),
    ];

    final encodedPng = await Isolate.run<Uint8List>(() {
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        throw StateError('Could not decode image for Magic Erase.');
      }
      var working = decoded;
      final longest = math.max(working.width, working.height);
      if (longest > _kMaxMagicEraseDimension) {
        final scale = _kMaxMagicEraseDimension / longest;
        working = img.copyResize(
          working,
          width: math.max(1, (working.width * scale).round()),
          height: math.max(1, (working.height * scale).round()),
          interpolation: img.Interpolation.linear,
        );
      }
      final src = working.convert(numChannels: 4);
      final w = src.width;
      final h = src.height;
      final mask = Uint8List(w * h);

      for (final stroke in strokePayloads) {
        _stampStrokeCoords(mask, w, h, stroke.strokeWidth, stroke.points);
      }

      final out = img.Image.from(src);
      _heal(out, mask, w, h);
      return Uint8List.fromList(img.encodePng(out));
    });

    final dir = await getTemporaryDirectory();
    final outPath =
        '${dir.path}/clipkit_erase_${DateTime.now().millisecondsSinceEpoch}.png';
    await File(outPath).writeAsBytes(encodedPng);
    return outPath;
  }

  static void _stampStrokeCoords(
    Uint8List mask,
    int w,
    int h,
    double strokeWidth,
    List<({double x, double y})> points,
  ) {
    if (points.isEmpty) return;
    final radius = math.max(
      2,
      (strokeWidth / 200.0 * math.min(w, h)).round(),
    );
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final cx = (p.x.clamp(0.0, 1.0) * (w - 1)).round();
      final cy = (p.y.clamp(0.0, 1.0) * (h - 1)).round();
      _fillCircle(mask, w, h, cx, cy, radius);
      if (i > 0) {
        final prev = points[i - 1];
        final px = (prev.x.clamp(0.0, 1.0) * (w - 1)).round();
        final py = (prev.y.clamp(0.0, 1.0) * (h - 1)).round();
        _fillLine(mask, w, h, px, py, cx, cy, radius);
      }
    }
  }

  static void _fillCircle(
    Uint8List mask,
    int w,
    int h,
    int cx,
    int cy,
    int r,
  ) {
    final r2 = r * r;
    for (var dy = -r; dy <= r; dy++) {
      for (var dx = -r; dx <= r; dx++) {
        if (dx * dx + dy * dy > r2) continue;
        final x = cx + dx;
        final y = cy + dy;
        if (x < 0 || y < 0 || x >= w || y >= h) continue;
        mask[y * w + x] = 1;
      }
    }
  }

  static void _fillLine(
    Uint8List mask,
    int w,
    int h,
    int x0,
    int y0,
    int x1,
    int y1,
    int r,
  ) {
    final steps = math.max(1, math.max((x1 - x0).abs(), (y1 - y0).abs()));
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final x = (x0 + (x1 - x0) * t).round();
      final y = (y0 + (y1 - y0) * t).round();
      _fillCircle(mask, w, h, x, y, r);
    }
  }

  /// Outside-in heal: repeatedly fill mask pixels that have known neighbors.
  static void _heal(img.Image out, Uint8List mask, int w, int h) {
    var remaining = 0;
    for (final v in mask) {
      if (v != 0) remaining++;
    }
    if (remaining == 0) return;

    final work = Uint8List.fromList(mask);
    var guard = remaining + w + h;
    while (remaining > 0 && guard-- > 0) {
      final frontier = <int>[];
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final i = y * w + x;
          if (work[i] == 0) continue;
          if (_hasKnownNeighbor(work, w, h, x, y)) {
            frontier.add(i);
          }
        }
      }
      if (frontier.isEmpty) {
        // Isolated blobs — fill with global mean of known pixels.
        var r = 0, g = 0, b = 0, a = 0, n = 0;
        for (var i = 0; i < work.length; i++) {
          if (work[i] != 0) continue;
          final p = out.getPixel(i % w, i ~/ w);
          r += p.r.toInt();
          g += p.g.toInt();
          b += p.b.toInt();
          a += p.a.toInt();
          n++;
        }
        if (n == 0) break;
        final fill = img.ColorRgba8(r ~/ n, g ~/ n, b ~/ n, a ~/ n);
        for (var i = 0; i < work.length; i++) {
          if (work[i] == 0) continue;
          out.setPixel(i % w, i ~/ w, fill);
          work[i] = 0;
          remaining--;
        }
        break;
      }

      for (final i in frontier) {
        final x = i % w;
        final y = i ~/ w;
        final color = _sampleNeighbors(out, work, w, h, x, y);
        out.setPixel(x, y, color);
        work[i] = 0;
        remaining--;
      }
    }
  }

  static bool _hasKnownNeighbor(Uint8List work, int w, int h, int x, int y) {
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        if (dx == 0 && dy == 0) continue;
        final nx = x + dx;
        final ny = y + dy;
        if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
        if (work[ny * w + nx] == 0) return true;
      }
    }
    return false;
  }

  static img.ColorRgba8 _sampleNeighbors(
    img.Image out,
    Uint8List work,
    int w,
    int h,
    int x,
    int y,
  ) {
    var r = 0, g = 0, b = 0, a = 0, n = 0;
    for (var dy = -2; dy <= 2; dy++) {
      for (var dx = -2; dx <= 2; dx++) {
        if (dx == 0 && dy == 0) continue;
        final nx = x + dx;
        final ny = y + dy;
        if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
        if (work[ny * w + nx] != 0) continue;
        final p = out.getPixel(nx, ny);
        r += p.r.toInt();
        g += p.g.toInt();
        b += p.b.toInt();
        a += p.a.toInt();
        n++;
      }
    }
    if (n == 0) {
      final p = out.getPixel(x.clamp(0, w - 1), y.clamp(0, h - 1));
      return img.ColorRgba8(p.r.toInt(), p.g.toInt(), p.b.toInt(), p.a.toInt());
    }
    return img.ColorRgba8(r ~/ n, g ~/ n, b ~/ n, a ~/ n);
  }
}
