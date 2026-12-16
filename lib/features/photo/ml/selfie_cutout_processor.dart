// Static-image background cutout powered by ML Kit's selfie segmenter.
// Runs once per (source image, mode) pair and bakes the result into a new
// PNG on disk — the rest of the photo editor (filters/crop/frame/doodle/
// export) then treats that PNG exactly like any other source image, so no
// other rendering code needs to know segmentation happened at all.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:google_mlkit_selfie_segmentation/google_mlkit_selfie_segmentation.dart';
import 'package:path_provider/path_provider.dart';

enum SelfieCutoutMode { none, removeBackground, greenScreen, neonOutline }

/// Neon tint used for the [SelfieCutoutMode.neonOutline] glow.
const int kNeonOutlineColor = 0xFF00E5FF;

/// Fill color used for the [SelfieCutoutMode.greenScreen] background.
const int kGreenScreenColor = 0xFF00B140;

/// Maximum working dimension for selfie cutout to prevent 48MP OOMs.
const int _kMaxCutoutDimension = 2048;

class SelfieCutoutProcessor {
  SelfieCutoutProcessor._();

  static SelfieSegmenter? _segmenter;

  static SelfieSegmenter _ensureSegmenter() {
    return _segmenter ??= SelfieSegmenter(mode: SegmenterMode.single);
  }

  /// Runs selfie segmentation on [sourcePath] and bakes [mode] into a new
  /// PNG saved under the app's temp directory. Returns its file path.
  static Future<String> process({
    required String sourcePath,
    required SelfieCutoutMode mode,
  }) async {
    assert(mode != SelfieCutoutMode.none);

    final inputImage = InputImage.fromFilePath(sourcePath);
    final mask = await _ensureSegmenter().processImage(inputImage);
    if (mask == null) {
      throw StateError('Selfie segmentation returned no mask for $sourcePath');
    }

    final sourceBytes = await File(sourcePath).readAsBytes();
    final probeCodec = await ui.instantiateImageCodec(sourceBytes);
    final probeFrame = await probeCodec.getNextFrame();
    var sourceImage = probeFrame.image;
    probeCodec.dispose();

    // Downscale oversized (e.g. 48MP) sources to avoid GPU/RAM OOM.
    if (sourceImage.width > _kMaxCutoutDimension ||
        sourceImage.height > _kMaxCutoutDimension) {
      final isWide = sourceImage.width >= sourceImage.height;
      sourceImage.dispose();
      final resizedCodec = await ui.instantiateImageCodec(
        sourceBytes,
        targetWidth: isWide ? _kMaxCutoutDimension : null,
        targetHeight: isWide ? null : _kMaxCutoutDimension,
      );
      final resizedFrame = await resizedCodec.getNextFrame();
      sourceImage = resizedFrame.image;
      resizedCodec.dispose();
    }

    final maskImage = await _maskToImage(mask);

    final width = sourceImage.width;
    final height = sourceImage.height;
    final rect = ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
    final maskRect = ui.Rect.fromLTWH(
      0,
      0,
      maskImage.width.toDouble(),
      maskImage.height.toDouble(),
    );
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, rect);

    switch (mode) {
      case SelfieCutoutMode.removeBackground:
        _drawForegroundOnly(canvas, rect, maskRect, sourceImage, maskImage);
      case SelfieCutoutMode.greenScreen:
        canvas.drawRect(
          rect,
          ui.Paint()..color = const ui.Color(kGreenScreenColor),
        );
        _drawForegroundOnly(canvas, rect, maskRect, sourceImage, maskImage);
      case SelfieCutoutMode.neonOutline:
        // Glow: the foreground silhouette, tinted and blurred, sitting
        // behind the normal photo — reads as a neon rim around the subject
        // without needing true edge-detection on the mask.
        canvas.saveLayer(rect, ui.Paint());
        final glowPaint = ui.Paint()
          ..filterQuality = ui.FilterQuality.high
          ..colorFilter = const ui.ColorFilter.mode(
            ui.Color(kNeonOutlineColor),
            ui.BlendMode.srcIn,
          )
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: width * 0.012,
            sigmaY: width * 0.012,
          );
        canvas.drawImageRect(maskImage, maskRect, rect, glowPaint);
        canvas.restore();
        canvas.drawImage(sourceImage, ui.Offset.zero, ui.Paint());
      case SelfieCutoutMode.none:
        break;
    }

    final picture = recorder.endRecording();
    final finalImage = await picture.toImage(width, height);
    final byteData = await finalImage.toByteData(
      format: ui.ImageByteFormat.png,
    );
    sourceImage.dispose();
    maskImage.dispose();
    finalImage.dispose();
    picture.dispose();

    if (byteData == null) {
      throw StateError('Failed to encode selfie cutout to PNG.');
    }

    final dir = await getTemporaryDirectory();
    final outPath =
        '${dir.path}/clipkit_cutout_${mode.name}_'
        '${DateTime.now().millisecondsSinceEpoch}.png';
    await File(outPath).writeAsBytes(byteData.buffer.asUint8List());
    return outPath;
  }

  /// Draws [source] clipped to [mask]'s per-pixel confidence (alpha), scaling
  /// ML Kit's lower-res mask smoothly across the full photo [rect].
  static void _drawForegroundOnly(
    ui.Canvas canvas,
    ui.Rect rect,
    ui.Rect maskRect,
    ui.Image source,
    ui.Image mask,
  ) {
    canvas.saveLayer(rect, ui.Paint());
    canvas.drawImage(source, ui.Offset.zero, ui.Paint());
    canvas.drawImageRect(
      mask,
      maskRect,
      rect,
      ui.Paint()
        ..blendMode = ui.BlendMode.dstIn
        ..filterQuality = ui.FilterQuality.high,
    );
    canvas.restore();
  }

  /// Converts ML Kit's per-pixel confidence buffer (0.0 background .. 1.0
  /// person) into a white image whose alpha channel IS that confidence —
  /// drawable directly with [ui.BlendMode.dstIn]/`srcIn` to cut out or tint
  /// the foreground silhouette.
  static Future<ui.Image> _maskToImage(SegmentationMask mask) async {
    final width = mask.width;
    final height = mask.height;
    final confidences = mask.confidences;
    final pixels = Uint8List(width * height * 4);
    for (var i = 0; i < confidences.length; i++) {
      final alpha = (confidences[i] * 255).round().clamp(0, 255);
      final o = i * 4;
      pixels[o] = 255;
      pixels[o + 1] = 255;
      pixels[o + 2] = 255;
      pixels[o + 3] = alpha;
    }
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(
      pixels,
      width,
      height,
      ui.PixelFormat.rgba8888,
      completer.complete,
    );
    return completer.future;
  }

  static Future<void> dispose() async {
    final active = _segmenter;
    _segmenter = null;
    if (active != null) {
      await active.close();
    }
  }
}
