// Detects where a face sits in a video clip (one representative frame) so
// "Auto Reframe" can bias the clip's existing crop pan toward it instead
// of leaving a vertical/portrait crop centered on whatever happened to be
// in the middle of a 16:9 source.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:path_provider/path_provider.dart';

class NoFaceDetectedException implements Exception {
  @override
  String toString() => 'No face detected in this clip.';
}

/// Largest face's horizontal center, in source-frame pixels, plus the
/// frame's own pixel size (needed to convert that into a crop offset).
class ReframeFaceResult {
  const ReframeFaceResult({
    required this.faceCenterX,
    required this.faceCenterY,
    required this.frameWidth,
    required this.frameHeight,
  });

  final double faceCenterX;
  final double faceCenterY;
  final int frameWidth;
  final int frameHeight;
}

class ReframeFaceProcessor {
  ReframeFaceProcessor._();

  static final _detector = FaceDetector(
    options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate),
  );

  /// Extracts one frame from [sourcePath] at [sampleAtMs] and detects the
  /// largest face in it. Throws [NoFaceDetectedException] if none found
  /// (or the frame couldn't be extracted/decoded).
  static Future<ReframeFaceResult> detectFace({
    required String sourcePath,
    required int sampleAtMs,
  }) async {
    final dir = await getTemporaryDirectory();
    final framePath =
        '${dir.path}/clipkit_reframe_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final command =
        '-y -ss ${(sampleAtMs / 1000).toStringAsFixed(3)} -i "$sourcePath" -vframes 1 "$framePath"';
    final session = await FFmpegKit.execute(command);
    final returnCode = await session.getReturnCode();
    if (!ReturnCode.isSuccess(returnCode) || !File(framePath).existsSync()) {
      throw NoFaceDetectedException();
    }

    try {
      final faces = await _detector.processImage(
        InputImage.fromFilePath(framePath),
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

      final bytes = await File(framePath).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final width = frame.image.width;
      final height = frame.image.height;
      frame.image.dispose();

      return ReframeFaceResult(
        faceCenterX: largest.boundingBox.center.dx,
        faceCenterY: largest.boundingBox.center.dy,
        frameWidth: width,
        frameHeight: height,
      );
    } finally {
      try {
        await File(framePath).delete();
      } catch (_) {
        // Best-effort temp-file cleanup.
      }
    }
  }

  static Future<void> dispose() => _detector.close();
}
