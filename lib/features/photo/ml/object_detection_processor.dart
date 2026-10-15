// Static-image object detection powered by ML Kit: smart auto-crop (crop
// to the most prominent detected object) and privacy/gesture blur or
// labeled bounding boxes (baked into a new PNG), using the same one-shot
// pattern as the selfie-cutout and face-beauty processors.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:google_mlkit_object_detection/google_mlkit_object_detection.dart';
import 'package:path_provider/path_provider.dart';

enum ObjectDetectionMode { none, privacyBlur, labelBoxes }

const int kObjectBoxColor = 0xFFFFC107;

/// Fractional crop rect (0..1 of the full source image) — same convention
/// as [PhotoCropBox].
class ObjectCropFraction {
  const ObjectCropFraction({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.label,
  });

  final double left;
  final double top;
  final double right;
  final double bottom;

  /// Best-guess label for the object that was cropped to, e.g. "person" —
  /// shown to the user as confirmation since a silent crop with no
  /// feedback is easy to mistake for nothing having happened.
  final String label;
}

class NoObjectDetectedException implements Exception {
  @override
  String toString() => 'No object detected in the photo.';
}

class ObjectDetectionProcessor {
  ObjectDetectionProcessor._();

  static final _detector = ObjectDetector(
    options: ObjectDetectorOptions(
      mode: DetectionMode.single,
      classifyObjects: true,
      multipleObjects: true,
    ),
  );

  /// Detects the most prominent object (largest bounding box) in
  /// [sourcePath] and returns its box as a padded fractional crop rect.
  /// Throws [NoObjectDetectedException] if nothing was detected.
  static Future<ObjectCropFraction> computeAutoCropFraction(
    String sourcePath,
  ) async {
    final objects = await _detect(sourcePath);
    if (objects.isEmpty) throw NoObjectDetectedException();

    final sourceBytes = await File(sourcePath).readAsBytes();
    final codec = await ui.instantiateImageCodec(sourceBytes);
    final frame = await codec.getNextFrame();
    final width = frame.image.width.toDouble();
    final height = frame.image.height.toDouble();
    frame.image.dispose();

    DetectedObject? largest;
    double largestArea = 0;
    for (final object in objects) {
      final area = object.boundingBox.width * object.boundingBox.height;
      if (area > largestArea) {
        largestArea = area;
        largest = object;
      }
    }
    final box = largest!.boundingBox;

    // 10% padding around the box so the crop doesn't hug the subject's
    // edges exactly — a little breathing room reads as intentional
    // framing rather than a clipped-off object.
    final padX = box.width * 0.1;
    final padY = box.height * 0.1;
    final left = ((box.left - padX) / width).clamp(0.0, 1.0);
    final top = ((box.top - padY) / height).clamp(0.0, 1.0);
    final right = ((box.right + padX) / width).clamp(0.0, 1.0);
    final bottom = ((box.bottom + padY) / height).clamp(0.0, 1.0);

    return ObjectCropFraction(
      left: left,
      top: top,
      right: right,
      bottom: bottom,
      label: largest.labels.isNotEmpty ? largest.labels.first.text : 'Object',
    );
  }

  /// Runs object detection on [sourcePath] and bakes [mode] (privacy blur
  /// over every detected object, or labeled bounding boxes) into a new PNG
  /// saved under the app's temp directory. Returns its file path.
  static Future<String> process({
    required String sourcePath,
    required ObjectDetectionMode mode,
  }) async {
    assert(mode != ObjectDetectionMode.none);

    final objects = await _detect(sourcePath);
    if (objects.isEmpty) throw NoObjectDetectedException();

    final sourceBytes = await File(sourcePath).readAsBytes();
    final codec = await ui.instantiateImageCodec(sourceBytes);
    final frame = await codec.getNextFrame();
    final sourceImage = frame.image;

    final width = sourceImage.width;
    final height = sourceImage.height;
    final rect = ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder, rect);
    canvas.drawImage(sourceImage, ui.Offset.zero, ui.Paint());

    switch (mode) {
      case ObjectDetectionMode.privacyBlur:
        _drawPrivacyBlur(canvas, sourceImage, objects, width);
      case ObjectDetectionMode.labelBoxes:
        _drawLabelBoxes(canvas, objects, width);
      case ObjectDetectionMode.none:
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
      throw StateError('Failed to encode object detection result to PNG.');
    }

    final dir = await getTemporaryDirectory();
    final outPath =
        '${dir.path}/clipkit_object_${mode.name}_'
        '${DateTime.now().millisecondsSinceEpoch}.png';
    await File(outPath).writeAsBytes(byteData.buffer.asUint8List());
    return outPath;
  }

  static Future<List<DetectedObject>> _detect(String sourcePath) {
    return _detector.processImage(InputImage.fromFilePath(sourcePath));
  }

  /// Number of distinct objects detected in [sourcePath] — used to weigh
  /// how much cell area a photo "deserves" in a collage layout suggestion.
  static Future<int> detectObjectCount(String sourcePath) async {
    try {
      return (await _detect(sourcePath)).length;
    } catch (_) {
      return 0;
    }
  }

  /// Blurs each detected object's bounding box (expanded slightly so the
  /// blur fully covers the subject, not just its tightest box) — useful
  /// for blurring out faces/plates/screens for privacy, or any gesture the
  /// user wants obscured.
  static void _drawPrivacyBlur(
    ui.Canvas canvas,
    ui.Image source,
    List<DetectedObject> objects,
    int imageWidth,
  ) {
    for (final object in objects) {
      final box = object.boundingBox.inflate(object.boundingBox.width * 0.08);
      canvas.save();
      canvas.clipRect(box);
      canvas.drawImage(
        source,
        ui.Offset.zero,
        ui.Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: imageWidth * 0.03,
            sigmaY: imageWidth * 0.03,
          ),
      );
      canvas.restore();
    }
  }

  /// Draws a labeled bounding box per detected object, InShot/CapCut
  /// "object tracker" debug-overlay style.
  static void _drawLabelBoxes(
    ui.Canvas canvas,
    List<DetectedObject> objects,
    int imageWidth,
  ) {
    final boxPaint = ui.Paint()
      ..color = const ui.Color(kObjectBoxColor)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = imageWidth * 0.004;
    final fontSize = imageWidth * 0.028;

    for (final object in objects) {
      canvas.drawRect(object.boundingBox, boxPaint);
      final label = object.labels.isNotEmpty
          ? object.labels.first.text
          : 'Object';
      final builder =
          ui.ParagraphBuilder(
              ui.ParagraphStyle(fontSize: fontSize, fontWeight: ui.FontWeight.w600),
            )
            ..pushStyle(ui.TextStyle(color: const ui.Color(0xFF1A1A1A)))
            ..addText(' $label ');
      final paragraph = builder.build()
        ..layout(ui.ParagraphConstraints(width: imageWidth.toDouble()));
      final tagRect = ui.Rect.fromLTWH(
        object.boundingBox.left,
        (object.boundingBox.top - paragraph.height).clamp(
          0.0,
          double.infinity,
        ),
        paragraph.width,
        paragraph.height,
      );
      canvas.drawRect(tagRect, ui.Paint()..color = const ui.Color(kObjectBoxColor));
      canvas.drawParagraph(paragraph, tagRect.topLeft);
    }
  }

  static Future<void> dispose() => _detector.close();
}
