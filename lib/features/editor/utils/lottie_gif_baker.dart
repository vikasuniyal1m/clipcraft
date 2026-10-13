// Bakes a Lottie (vector) animation into a real animated GIF file, so the
// existing ffmpeg/pve video-export pipelines — which composite stickers
// from a file path — can treat it exactly like any other GIF sticker.
//
// Renders directly off LottieDrawable.draw(canvas, rect) (pure dart:ui, no
// widget tree / BuildContext / Overlay needed — the lottie package exposes
// this specifically for headless rendering) into N still frames, then
// encodes those frames as an animated GIF via the `image` package.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart' show BoxFit;
import 'package:flutter/services.dart' show rootBundle;
import 'package:image/image.dart' as img;
import 'package:lottie/lottie.dart';
import 'package:path_provider/path_provider.dart';

class LottieGifBaker {
  LottieGifBaker._();

  /// In-memory session cache — avoids re-baking the same animation for
  /// every export within one app run. Keyed by asset path.
  static final Map<String, String> _cache = {};

  /// Total played-back duration of each baked loop, in seconds. Matches
  /// the ~2s loop length of the bundled sample animations (60 frames at
  /// 30fps — see assets/lottie/*.json).
  static const double _loopSeconds = 2.0;

  /// Output GIF frame count — enough for a visibly smooth loop without
  /// producing an oversized overlay file.
  static const int _frameCount = 12;

  /// Square render size, in pixels, for the baked GIF.
  static const int _size = 160;

  /// Bakes the Lottie animation at [assetPath] into an animated GIF,
  /// cached on disk by asset path so repeat exports reuse it. Returns the
  /// GIF's file path.
  static Future<String> bakeAsset(String assetPath) async {
    final dir = await getTemporaryDirectory();
    final safeName = assetPath
        .replaceAll('/', '_')
        .replaceAll('.', '_')
        .replaceAll(r'\', '_');
    final outPath = '${dir.path}/clipkit_lottie_gif_$safeName.gif';

    final cached = _cache[assetPath];
    if (cached != null && File(cached).existsSync()) return cached;
    if (File(outPath).existsSync()) {
      _cache[assetPath] = outPath;
      return outPath;
    }

    final data = await rootBundle.load(assetPath);
    final composition = await LottieComposition.fromBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    final drawable = LottieDrawable(composition);

    // Octree quantization is far faster than the default neural-net
    // quantizer for these flat-color vector animations — there's no
    // photographic gradient detail here that would benefit from it.
    final encoder = img.GifEncoder(
      repeat: 0,
      quantizerType: img.QuantizerType.octree,
    );
    final frameDurationCentiSec = ((_loopSeconds * 100) / _frameCount).round();
    final rect = ui.Rect.fromLTWH(0, 0, _size.toDouble(), _size.toDouble());

    for (var i = 0; i < _frameCount; i++) {
      final progress = _frameCount == 1 ? 0.0 : i / _frameCount;
      drawable.setProgress(progress);

      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder, rect);
      drawable.draw(canvas, rect, fit: BoxFit.contain);
      final picture = recorder.endRecording();
      final uiImage = await picture.toImage(_size, _size);
      final byteData = await uiImage.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      uiImage.dispose();
      picture.dispose();
      if (byteData == null) continue;

      final frame = img.Image.fromBytes(
        width: _size,
        height: _size,
        bytes: byteData.buffer,
        numChannels: 4,
        order: img.ChannelOrder.rgba,
      );
      encoder.addFrame(frame, duration: frameDurationCentiSec);
    }

    final bytes = encoder.finish();
    if (bytes == null) {
      throw StateError('GIF encoding produced no output for $assetPath.');
    }

    await File(outPath).writeAsBytes(bytes);
    _cache[assetPath] = outPath;
    return outPath;
  }
}
