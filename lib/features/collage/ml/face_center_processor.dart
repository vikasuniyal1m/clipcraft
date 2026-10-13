// Detects the largest face in a collage cell's photo so the cell's own
// pan/zoom transform can be set to keep that face centered, instead of
// the cover-fit crop cutting it off by default.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

class NoFaceDetectedException implements Exception {
  @override
  String toString() => 'No face detected in this photo.';
}

/// The largest detected face's center, in source-image pixel coordinates,
/// alongside the image's own pixel size (needed to convert that center
/// into a [CollageCellTransform] pan/zoom).
class FaceCenterResult {
  const FaceCenterResult({
    required this.centerX,
    required this.centerY,
    required this.imageWidth,
    required this.imageHeight,
  });

  final double centerX;
  final double centerY;
  final int imageWidth;
  final int imageHeight;
}

class FaceCenterProcessor {
  FaceCenterProcessor._();

  static final _detector = FaceDetector(
    options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate),
  );

  /// Detects the largest face in [sourcePath]. Throws
  /// [NoFaceDetectedException] if none was found.
  static Future<FaceCenterResult> detectLargestFace(String sourcePath) async {
    final faces = await _detector.processImage(
      InputImage.fromFilePath(sourcePath),
    );
    if (faces.isEmpty) throw NoFaceDetectedException();

    var largest = faces.first;
    var largestArea = largest.boundingBox.width * largest.boundingBox.height;
    for (final face in faces.skip(1)) {
      final area = face.boundingBox.width * face.boundingBox.height;
      if (area > largestArea) {
        largestArea = area;
        largest = face;
      }
    }

    final bytes = await File(sourcePath).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final width = frame.image.width;
    final height = frame.image.height;
    frame.image.dispose();

    return FaceCenterResult(
      centerX: largest.boundingBox.center.dx,
      centerY: largest.boundingBox.center.dy,
      imageWidth: width,
      imageHeight: height,
    );
  }

  static Future<void> dispose() => _detector.close();
}
