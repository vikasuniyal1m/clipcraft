// Video Magic Erase: brush mid-frame → template-track bbox → heal each sample.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../photo/ml/magic_erase_processor.dart';
import '../../photo/models/doodle_stroke.dart';

class MagicEraseBakeException implements Exception {
  MagicEraseBakeException([this.message = 'Could not bake magic erase.']);

  final String message;

  @override
  String toString() => message;
}

/// Bakes a tracked heal path across [sourcePath] using brush [strokes].
class VideoMagicEraseProcessor {
  VideoMagicEraseProcessor._();

  /// Grabs one still from [sourcePath] for the brush UI.
  static Future<String> extractBrushFrame({
    required String sourcePath,
    required int trimStartMs,
    required int trimEndMs,
  }) async {
    final sampleAtMs =
        trimStartMs + ((trimEndMs - trimStartMs) / 2).round();
    final dir = await getTemporaryDirectory();
    final framePath =
        '${dir.path}/clipkit_merase_ui_${DateTime.now().microsecondsSinceEpoch}.jpg';
    final extract = await FFmpegKit.execute(
      '-y -ss ${(sampleAtMs / 1000).toStringAsFixed(3)} -i "$sourcePath" '
      '-frames:v 1 -q:v 3 "$framePath"',
    );
    final extractCode = await extract.getReturnCode();
    if (!ReturnCode.isSuccess(extractCode) || !File(framePath).existsSync()) {
      throw MagicEraseBakeException('Could not grab a frame to erase.');
    }
    return framePath;
  }

  /// Tracks the brushed region across the trim window and heals each sample.
  static Future<String> bake({
    required String sourcePath,
    required int trimStartMs,
    required int trimEndMs,
    required List<DoodleStroke> strokes,
  }) async {
    if (strokes.isEmpty) {
      throw MagicEraseBakeException('Paint the area to erase first.');
    }

    final spanMs = (trimEndMs - trimStartMs).clamp(200, 1 << 30);
    final fps = spanMs > 20000
        ? 4.0
        : spanMs > 10000
            ? 6.0
            : 8.0;
    final estimated = (spanMs / 1000.0 * fps).ceil().clamp(4, 120);
    final useFps = estimated >= 120
        ? (120 * 1000.0 / spanMs).clamp(2.0, fps)
        : fps;

    final work = await Directory(
      '${(await getTemporaryDirectory()).path}/clipkit_merase_trk_'
      '${DateTime.now().microsecondsSinceEpoch}',
    ).create(recursive: true);

    try {
      final rawPattern = p.join(work.path, 'raw_%04d.jpg');
      final extract = await FFmpegKit.execute(
        '-y -ss ${(trimStartMs / 1000).toStringAsFixed(3)} '
        '-i "$sourcePath" '
        '-t ${(spanMs / 1000).toStringAsFixed(3)} '
        '-vf "fps=$useFps,scale=480:-2" -q:v 4 "$rawPattern"',
      );
      final extractCode = await extract.getReturnCode();
      if (!ReturnCode.isSuccess(extractCode)) {
        throw MagicEraseBakeException('Could not extract frames to erase.');
      }

      final rawFrames = work
          .listSync()
          .whereType<File>()
          .where((f) => f.path.contains('raw_') && f.path.endsWith('.jpg'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      if (rawFrames.length < 2) {
        // Fallback: single-frame static bake.
        return _bakeStaticOverlay(
          sourcePath: sourcePath,
          trimStartMs: trimStartMs,
          trimEndMs: trimEndMs,
          strokes: strokes,
        );
      }

      final midIndex = rawFrames.length ~/ 2;
      final midBytes = await rawFrames[midIndex].readAsBytes();
      final midImg = img.decodeImage(midBytes);
      if (midImg == null) {
        throw MagicEraseBakeException('Could not decode erase frame.');
      }
      final fw = midImg.width;
      final fh = midImg.height;
      final baseBox = _padEven(_strokeBounds(strokes, fw, fh), fw, fh);

      final template = img.copyCrop(
        midImg,
        x: baseBox.x,
        y: baseBox.y,
        width: baseBox.w,
        height: baseBox.h,
      );

      final boxes = List<({int x, int y, int w, int h})?>.filled(
        rawFrames.length,
        null,
      );
      boxes[midIndex] = baseBox;

      // Track forward / backward with template match.
      var prev = baseBox;
      for (var i = midIndex + 1; i < rawFrames.length; i++) {
        final decoded = img.decodeImage(await rawFrames[i].readAsBytes());
        if (decoded == null) {
          boxes[i] = prev;
          continue;
        }
        prev = _matchTemplate(
          frame: decoded,
          template: template,
          guessX: prev.x,
          guessY: prev.y,
          boxW: baseBox.w,
          boxH: baseBox.h,
        );
        boxes[i] = prev;
      }
      prev = baseBox;
      for (var i = midIndex - 1; i >= 0; i--) {
        final decoded = img.decodeImage(await rawFrames[i].readAsBytes());
        if (decoded == null) {
          boxes[i] = prev;
          continue;
        }
        prev = _matchTemplate(
          frame: decoded,
          template: template,
          guessX: prev.x,
          guessY: prev.y,
          boxW: baseBox.w,
          boxH: baseBox.h,
        );
        boxes[i] = prev;
      }

      var ok = 0;
      for (var i = 0; i < rawFrames.length; i++) {
        final box = boxes[i] ?? baseBox;
        final dxNorm = (box.x - baseBox.x) / fw;
        final dyNorm = (box.y - baseBox.y) / fh;
        final shifted = _shiftStrokes(strokes, dxNorm, dyNorm);
        final outName = 'cut_${(i + 1).toString().padLeft(4, '0')}.png';
        final outPath = p.join(work.path, outName);
        try {
          final healed = await MagicEraseProcessor.process(
            sourcePath: rawFrames[i].path,
            strokes: shifted,
          );
          await File(healed).copy(outPath);
          try {
            await File(healed).delete();
          } catch (_) {}
          ok++;
        } catch (_) {
          // Hold previous healed frame if possible.
          if (ok > 0) {
            final prevCut = p.join(
              work.path,
              'cut_${ok.toString().padLeft(4, '0')}.png',
            );
            if (File(prevCut).existsSync()) {
              await File(prevCut).copy(outPath);
              ok++;
            }
          }
        }
      }
      if (ok < 2) {
        throw MagicEraseBakeException('Could not heal tracked frames.');
      }

      final outPath =
          '${(await getTemporaryDirectory()).path}/clipkit_magicerase_'
          '${DateTime.now().millisecondsSinceEpoch}.mp4';
      final cutPattern = p.join(work.path, 'cut_%04d.png');
      final mux = await FFmpegKit.execute(
        '-y -framerate $useFps -i "$cutPattern" '
        '-ss ${(trimStartMs / 1000).toStringAsFixed(3)} '
        '-t ${(spanMs / 1000).toStringAsFixed(3)} '
        '-i "$sourcePath" '
        '-map 0:v:0 -map 1:a? '
        '-c:v libx264 -preset veryfast -pix_fmt yuv420p '
        '-c:a aac -shortest "$outPath"',
      );
      final muxCode = await mux.getReturnCode();
      if (!ReturnCode.isSuccess(muxCode) || !File(outPath).existsSync()) {
        final silent = await FFmpegKit.execute(
          '-y -framerate $useFps -i "$cutPattern" '
          '-c:v libx264 -preset veryfast -pix_fmt yuv420p '
          '-t ${(spanMs / 1000).toStringAsFixed(3)} "$outPath"',
        );
        final silentCode = await silent.getReturnCode();
        if (!ReturnCode.isSuccess(silentCode) || !File(outPath).existsSync()) {
          throw MagicEraseBakeException('Could not encode erased video.');
        }
      }
      return outPath;
    } finally {
      try {
        await work.delete(recursive: true);
      } catch (_) {}
    }
  }

  /// Legacy single-patch overlay when tracking cannot run.
  static Future<String> _bakeStaticOverlay({
    required String sourcePath,
    required int trimStartMs,
    required int trimEndMs,
    required List<DoodleStroke> strokes,
  }) async {
    final framePath = await extractBrushFrame(
      sourcePath: sourcePath,
      trimStartMs: trimStartMs,
      trimEndMs: trimEndMs,
    );
    final dir = await getTemporaryDirectory();
    try {
      final healedPath = await MagicEraseProcessor.process(
        sourcePath: framePath,
        strokes: strokes,
      );
      final bytes = await File(healedPath).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final fw = frame.image.width;
      final fh = frame.image.height;
      frame.image.dispose();
      final box = _padEven(_strokeBounds(strokes, fw, fh), fw, fh);
      final outPath =
          '${dir.path}/clipkit_magicerase_${DateTime.now().millisecondsSinceEpoch}.mp4';
      final patchPath =
          '${dir.path}/clipkit_merase_patch_${DateTime.now().microsecondsSinceEpoch}.png';
      final crop = await FFmpegKit.execute(
        '-y -i "$healedPath" -vf "crop=${box.w}:${box.h}:${box.x}:${box.y}" '
        '"$patchPath"',
      );
      final cropCode = await crop.getReturnCode();
      final command = ReturnCode.isSuccess(cropCode) && File(patchPath).existsSync()
          ? '-y -i "$sourcePath" -i "$patchPath" '
              '-filter_complex "[0:v][1:v]overlay=${box.x}:${box.y}:format=auto[vout]" '
              '-map "[vout]" -map 0:a? -c:v libx264 -preset veryfast -c:a copy '
              '"$outPath"'
          : '-y -i "$sourcePath" '
              '-vf "delogo=x=${box.x}:y=${box.y}:w=${box.w}:h=${box.h}:show=0" '
              '-c:v libx264 -preset veryfast -c:a copy "$outPath"';
      final session = await FFmpegKit.execute(command);
      final code = await session.getReturnCode();
      try {
        await File(healedPath).delete();
      } catch (_) {}
      try {
        await File(patchPath).delete();
      } catch (_) {}
      if (!ReturnCode.isSuccess(code) || !File(outPath).existsSync()) {
        throw MagicEraseBakeException('Could not encode erased video.');
      }
      return outPath;
    } finally {
      try {
        await File(framePath).delete();
      } catch (_) {}
    }
  }

  static List<DoodleStroke> _shiftStrokes(
    List<DoodleStroke> strokes,
    double dx,
    double dy,
  ) {
    return [
      for (final s in strokes)
        DoodleStroke(
          colorArgb: s.colorArgb,
          strokeWidth: s.strokeWidth,
          isEraser: s.isEraser,
          points: [
            for (final p in s.points)
              DoodlePoint(
                (p.x + dx).clamp(0.0, 1.0),
                (p.y + dy).clamp(0.0, 1.0),
              ),
          ],
        ),
    ];
  }

  static ({int x, int y, int w, int h}) _matchTemplate({
    required img.Image frame,
    required img.Image template,
    required int guessX,
    required int guessY,
    required int boxW,
    required int boxH,
    int searchRadius = 56,
  }) {
    final fw = frame.width;
    final fh = frame.height;
    final tw = template.width;
    final th = template.height;
    if (tw < 2 || th < 2 || fw < tw || fh < th) {
      return _padEven((x: guessX, y: guessY, w: boxW, h: boxH), fw, fh);
    }

    final minX = (guessX - searchRadius).clamp(0, fw - tw);
    final maxX = (guessX + searchRadius).clamp(0, fw - tw);
    final minY = (guessY - searchRadius).clamp(0, fh - th);
    final maxY = (guessY + searchRadius).clamp(0, fh - th);

    var bestScore = 1 << 62;
    var bestX = guessX.clamp(0, fw - tw);
    var bestY = guessY.clamp(0, fh - th);

    // Subsample template for speed.
    const step = 2;
    for (var y = minY; y <= maxY; y += 1) {
      for (var x = minX; x <= maxX; x += 1) {
        var score = 0;
        for (var ty = 0; ty < th; ty += step) {
          for (var tx = 0; tx < tw; tx += step) {
            final a = template.getPixel(tx, ty);
            final b = frame.getPixel(x + tx, y + ty);
            final dr = a.r.toInt() - b.r.toInt();
            final dg = a.g.toInt() - b.g.toInt();
            final db = a.b.toInt() - b.b.toInt();
            score += dr * dr + dg * dg + db * db;
            if (score >= bestScore) break;
          }
          if (score >= bestScore) break;
        }
        if (score < bestScore) {
          bestScore = score;
          bestX = x;
          bestY = y;
        }
      }
    }

    return _padEven((x: bestX, y: bestY, w: boxW, h: boxH), fw, fh);
  }

  static ({int x, int y, int w, int h}) _padEven(
    ({int x, int y, int w, int h}) box,
    int fw,
    int fh,
  ) {
    var x = (box.x - 4).clamp(0, fw - 2);
    var y = (box.y - 4).clamp(0, fh - 2);
    var w = (box.w + 8).clamp(2, fw - x);
    var h = (box.h + 8).clamp(2, fh - y);
    if (x.isOdd) x -= 1;
    if (y.isOdd) y -= 1;
    if (w.isOdd) w += 1;
    if (h.isOdd) h += 1;
    w = w.clamp(2, fw - x);
    h = h.clamp(2, fh - y);
    return (x: x, y: y, w: w, h: h);
  }

  static ({int x, int y, int w, int h}) _strokeBounds(
    List<DoodleStroke> strokes,
    int fw,
    int fh,
  ) {
    var minX = fw.toDouble();
    var minY = fh.toDouble();
    var maxX = 0.0;
    var maxY = 0.0;
    final minDim = math.min(fw, fh).toDouble();

    for (final stroke in strokes) {
      final radius = math.max(2.0, stroke.strokeWidth / 200.0 * minDim);
      for (final pt in stroke.points) {
        final cx = pt.x.clamp(0.0, 1.0) * (fw - 1);
        final cy = pt.y.clamp(0.0, 1.0) * (fh - 1);
        minX = math.min(minX, cx - radius);
        minY = math.min(minY, cy - radius);
        maxX = math.max(maxX, cx + radius);
        maxY = math.max(maxY, cy + radius);
      }
    }

    final x = minX.floor().clamp(0, fw - 1);
    final y = minY.floor().clamp(0, fh - 1);
    final w = (maxX.ceil() - x).clamp(2, fw - x);
    final h = (maxY.ceil() - y).clamp(2, fh - y);
    return (x: x, y: y, w: w, h: h);
  }
}
