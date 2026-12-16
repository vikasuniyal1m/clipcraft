// Detects the largest face in a collage cell's photo so the cell's own
// pan/zoom transform can be set to keep that face centered, instead of
// the cover-fit crop cutting it off by default.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

class NoFaceDetectedException implements Exception {
  @override
  String toString() => 'No face detected in this photo.';
}

/// Detected face (or upper-subject heuristic fallback) bounding box in
/// source-image pixel coordinates, alongside the image's pixel dimensions.
class FaceCenterResult {
  const FaceCenterResult({
    required this.centerX,
    required this.centerY,
    required this.imageWidth,
    required this.imageHeight,
    this.faceWidth = 0.0,
    this.faceHeight = 0.0,
    this.hasFace = true,
  });

  final double centerX;
  final double centerY;
  final int imageWidth;
  final int imageHeight;
  final double faceWidth;
  final double faceHeight;
  final bool hasFace;
}

class FaceCenterProcessor {
  FaceCenterProcessor._();

  static FaceDetector? _detector;
  static final Map<String, FaceCenterResult> _cache = {};
  static const int _maxCacheEntries = 64;

  static FaceDetector get _faceDetector => _detector ??= FaceDetector(
    options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate),
  );

  static Future<(int, int)?> _readImageSize(String sourcePath) async {
    try {
      final file = File(sourcePath);
      if (!file.existsSync()) return null;
      final bytes = await file.readAsBytes();
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          return (descriptor.width, descriptor.height);
        } finally {
          descriptor.dispose();
        }
      } finally {
        buffer.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  static void _putCache(String path, FaceCenterResult result) {
    if (_cache.length >= _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[path] = result;
  }

  /// Returns cached result if already analyzed for [sourcePath].
  static FaceCenterResult? cachedFor(String sourcePath) => _cache[sourcePath];

  /// Detects face bounding box(es) in [sourcePath] and caches the result.
  ///
  /// When no face is detected (or on-device detection fails), returns a safe
  /// upper-center subject fallback (`hasFace == false`) using the image's
  /// actual pixel dimensions so narrow/wide collage cells still frame cleanly.
  static Future<FaceCenterResult?> detectBestSubject(String sourcePath) async {
    final cached = _cache[sourcePath];
    if (cached != null) return cached;

    final size = await _readImageSize(sourcePath);
    if (size == null || size.$1 <= 0 || size.$2 <= 0) return null;
    final (width, height) = size;

    List<Face> faces = const [];
    try {
      faces = await _faceDetector.processImage(
        InputImage.fromFilePath(sourcePath),
      );
    } catch (_) {
      faces = const [];
    }

    if (faces.isEmpty) {
      final fallback = FaceCenterResult(
        centerX: width * 0.5,
        centerY: height * 0.36,
        imageWidth: width,
        imageHeight: height,
        faceWidth: width * 0.4,
        faceHeight: height * 0.35,
        hasFace: false,
      );
      _putCache(sourcePath, fallback);
      return fallback;
    }

    var largest = faces.first;
    var largestArea = largest.boundingBox.width * largest.boundingBox.height;
    for (final face in faces.skip(1)) {
      final area = face.boundingBox.width * face.boundingBox.height;
      if (area > largestArea) {
        largestArea = area;
        largest = face;
      }
    }

    // Union prominent secondary faces (>= 45% of primary face area) so two
    // nearby subjects stay framed together without clipping either face.
    var left = largest.boundingBox.left;
    var top = largest.boundingBox.top;
    var right = largest.boundingBox.right;
    var bottom = largest.boundingBox.bottom;
    for (final face in faces) {
      if (identical(face, largest)) continue;
      final area = face.boundingBox.width * face.boundingBox.height;
      if (area >= largestArea * 0.45) {
        left = math.min(left, face.boundingBox.left);
        top = math.min(top, face.boundingBox.top);
        right = math.max(right, face.boundingBox.right);
        bottom = math.max(bottom, face.boundingBox.bottom);
      }
    }

    final clampedLeft = left.clamp(0.0, width.toDouble());
    final clampedTop = top.clamp(0.0, height.toDouble());
    final clampedRight = right.clamp(clampedLeft, width.toDouble());
    final clampedBottom = bottom.clamp(clampedTop, height.toDouble());

    final result = FaceCenterResult(
      centerX: (clampedLeft + clampedRight) / 2,
      centerY: (clampedTop + clampedBottom) / 2,
      imageWidth: width,
      imageHeight: height,
      faceWidth: clampedRight - clampedLeft,
      faceHeight: clampedBottom - clampedTop,
      hasFace: true,
    );
    _putCache(sourcePath, result);
    return result;
  }

  /// Detects the largest face in [sourcePath]. Throws
  /// [NoFaceDetectedException] if none was found.
  static Future<FaceCenterResult> detectLargestFace(String sourcePath) async {
    final result = await detectBestSubject(sourcePath);
    if (result == null || !result.hasFace) {
      throw NoFaceDetectedException();
    }
    return result;
  }

  static Future<void> dispose() async {
    _cache.clear();
    final detector = _detector;
    _detector = null;
    if (detector != null) {
      await detector.close();
    }
  }
}
