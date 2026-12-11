// Static-image face beauty tools powered by ML Kit's face detector:
// skin smoothing (blur feathered to the detected face oval) and a face
// mesh overlay (contour/landmark wireframe). Same one-shot bake-to-PNG
// pattern as SelfieCutoutProcessor — the rest of the photo editor never
// needs to know ML Kit was involved.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:path_provider/path_provider.dart';

enum FaceBeautyMode { none, smoothSkin, faceMesh, softMakeup }

const int kFaceMeshColor = 0xFF00E5A8;

class FaceBeautyProcessor {
  FaceBeautyProcessor._();

  static final _detector = FaceDetector(
    options: FaceDetectorOptions(
      enableContours: true,
      enableLandmarks: true,
      enableClassification: true,
      performanceMode: FaceDetectorMode.accurate,
    ),
  );

  /// Expression-aware default smoothing intensity: less smoothing on a big
  /// smile (teeth/skin-texture detail reads as fake if over-blurred), more
  /// on a neutral/serious expression. ML Kit has no on-device age
  /// classifier, so this covers "expression-aware", not "age-aware".
  /// Falls back to 0.6 if no face/smile data is available.
  static Future<double> suggestIntensity(String sourcePath) async {
    try {
      final faces = await _detector.processImage(
        InputImage.fromFilePath(sourcePath),
      );
      final probs = [
        for (final f in faces)
          if (f.smilingProbability != null) f.smilingProbability!,
      ];
      if (probs.isEmpty) return 0.6;
      final avgSmile = probs.reduce((a, b) => a + b) / probs.length;
      return (0.75 - 0.3 * avgSmile).clamp(0.3, 0.8);
    } catch (_) {
      return 0.6;
    }
  }

  /// Runs face detection on [sourcePath] and bakes [mode] into a new PNG
  /// saved under the app's temp directory. Returns its file path. Throws
  /// [NoFaceDetectedException] if no face is found — callers should fall
  /// back to the plain photo rather than silently showing nothing changed.
  static Future<String> process({
    required String sourcePath,
    required FaceBeautyMode mode,
    double intensity = 0.6,
  }) async {
    assert(mode != FaceBeautyMode.none);

    final inputImage = InputImage.fromFilePath(sourcePath);
    final faces = await _detector.processImage(inputImage);
    if (faces.isEmpty) {
      throw NoFaceDetectedException();
    }

    final sourceBytes = await File(sourcePath).readAsBytes();
    final codec = await ui.instantiateImageCodec(sourceBytes);
    final frame = await codec.getNextFrame();
    final sourceImage = frame.image;

    final width = sourceImage.width;
    final height = sourceImage.height;
    final rect = ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, rect);

    switch (mode) {
      case FaceBeautyMode.smoothSkin:
        _drawSmoothedSkin(canvas, rect, sourceImage, faces, intensity, width);
      case FaceBeautyMode.faceMesh:
        canvas.drawImage(sourceImage, ui.Offset.zero, ui.Paint());
        _drawFaceMesh(canvas, faces, width);
      case FaceBeautyMode.softMakeup:
        canvas.drawImage(sourceImage, ui.Offset.zero, ui.Paint());
        _drawSoftMakeup(canvas, faces, intensity, width);
      case FaceBeautyMode.none:
        break;
    }

    final picture = recorder.endRecording();
    final finalImage = await picture.toImage(width, height);
    final byteData = await finalImage.toByteData(
      format: ui.ImageByteFormat.png,
    );
    sourceImage.dispose();
    finalImage.dispose();
    picture.dispose();

    if (byteData == null) {
      throw StateError('Failed to encode face beauty result to PNG.');
    }

    final dir = await getTemporaryDirectory();
    final outPath =
        '${dir.path}/clipkit_facebeauty_${mode.name}_'
        '${DateTime.now().millisecondsSinceEpoch}.png';
    await File(outPath).writeAsBytes(byteData.buffer.asUint8List());
    return outPath;
  }

  /// Draws the sharp photo, then blends in a blurred copy — clipped to the
  /// union of every detected face oval, feathered via a blurred clip mask
  /// so the smoothing fades out at the jaw/hairline instead of cutting
  /// off sharply — at [intensity] opacity.
  static void _drawSmoothedSkin(
    ui.Canvas canvas,
    ui.Rect rect,
    ui.Image source,
    List<Face> faces,
    double intensity,
    int imageWidth,
  ) {
    canvas.drawImage(source, ui.Offset.zero, ui.Paint());

    final facePath = ui.Path();
    for (final face in faces) {
      final oval = face.contours[FaceContourType.face]?.points;
      if (oval == null || oval.length < 3) continue;
      facePath.moveTo(oval.first.x.toDouble(), oval.first.y.toDouble());
      for (final p in oval.skip(1)) {
        facePath.lineTo(p.x.toDouble(), p.y.toDouble());
      }
      facePath.close();
    }
    if (facePath.getBounds().isEmpty) return;

    final featherSigma = imageWidth * 0.015;
    canvas.saveLayer(rect, ui.Paint());
    // A blurred clip mask feathers the smoothing's edge; drawing the path
    // itself (unblurred) first and letting MaskFilter soften it is cheaper
    // than building a separate offscreen mask image.
    canvas.drawPath(
      facePath,
      ui.Paint()
        ..color = ui.Color.fromARGB((255 * intensity).round(), 0, 0, 0)
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, featherSigma)
        ..blendMode = ui.BlendMode.dstATop,
    );
    canvas.drawImage(
      source,
      ui.Offset.zero,
      ui.Paint()
        ..blendMode = ui.BlendMode.srcIn
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: imageWidth * 0.006 * (0.5 + intensity),
          sigmaY: imageWidth * 0.006 * (0.5 + intensity),
        ),
    );
    canvas.restore();
  }

  /// Soft blush + lip tint from ML Kit landmarks (lightweight makeup).
  static void _drawSoftMakeup(
    ui.Canvas canvas,
    List<Face> faces,
    double intensity,
    int width,
  ) {
    final blushAlpha = (90 * intensity).round().clamp(0, 160);
    final lipAlpha = (110 * intensity).round().clamp(0, 180);
    final blushPaint = ui.Paint()
      ..color = ui.Color.fromARGB(blushAlpha, 255, 120, 140)
      ..maskFilter = ui.MaskFilter.blur(
        ui.BlurStyle.normal,
        width * 0.02,
      );
    final lipPaint = ui.Paint()
      ..color = ui.Color.fromARGB(lipAlpha, 190, 40, 70)
      ..style = ui.PaintingStyle.fill
      ..maskFilter = ui.MaskFilter.blur(
        ui.BlurStyle.normal,
        width * 0.008,
      );

    for (final face in faces) {
      final box = face.boundingBox;
      final cheekY = box.top + box.height * 0.55;
      final cheekR = box.width * 0.12;
      canvas.drawCircle(
        ui.Offset(box.left + box.width * 0.28, cheekY),
        cheekR,
        blushPaint,
      );
      canvas.drawCircle(
        ui.Offset(box.left + box.width * 0.72, cheekY),
        cheekR,
        blushPaint,
      );

      final upper = face.contours[FaceContourType.upperLipTop]?.points;
      final lower = face.contours[FaceContourType.lowerLipBottom]?.points;
      if (upper != null &&
          lower != null &&
          upper.length >= 3 &&
          lower.length >= 3) {
        final path = ui.Path()
          ..moveTo(upper.first.x.toDouble(), upper.first.y.toDouble());
        for (final p in upper.skip(1)) {
          path.lineTo(p.x.toDouble(), p.y.toDouble());
        }
        for (final p in lower.reversed) {
          path.lineTo(p.x.toDouble(), p.y.toDouble());
        }
        path.close();
        canvas.drawPath(path, lipPaint);
      }
    }
  }

  /// Draws every detected contour as a thin wireframe, InShot/Snapchat
  /// "face mesh" style.
  static void _drawFaceMesh(ui.Canvas canvas, List<Face> faces, int width) {
    final strokePaint = ui.Paint()
      ..color = const ui.Color(kFaceMeshColor).withValues(alpha: 0.85)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = width * 0.0025;
    final dotPaint = ui.Paint()..color = const ui.Color(kFaceMeshColor);
    final dotRadius = width * 0.0035;

    for (final face in faces) {
      for (final contour in face.contours.values) {
        final points = contour?.points;
        if (points == null || points.length < 2) continue;
        final path = ui.Path()
          ..moveTo(points.first.x.toDouble(), points.first.y.toDouble());
        for (final p in points.skip(1)) {
          path.lineTo(p.x.toDouble(), p.y.toDouble());
        }
        canvas.drawPath(path, strokePaint);
      }
      for (final landmark in face.landmarks.values) {
        final pos = landmark?.position;
        if (pos == null) continue;
        canvas.drawCircle(
          ui.Offset(pos.x.toDouble(), pos.y.toDouble()),
          dotRadius,
          dotPaint,
        );
      }
    }
  }

  static Future<void> dispose() => _detector.close();
}

class NoFaceDetectedException implements Exception {
  @override
  String toString() => 'No face detected in the photo.';
}
