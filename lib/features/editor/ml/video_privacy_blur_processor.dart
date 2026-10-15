// "Privacy Blur" for video: detects a face on one representative frame and
// bakes a blurred region over that area for the WHOLE clip into a new
// cached video file (static box, not per-frame tracking — multi-segment
// tracking would need a much riskier time-varying filter graph). Falls
// back to blurring the center third of the frame if no face is found, so
// the action always produces something instead of erroring out.
//
// Uses ffmpeg's standard split+crop+boxblur+overlay idiom — a well-known,
// widely-documented technique, not something invented fresh here.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:path_provider/path_provider.dart';

class VideoPrivacyBlurProcessor {
  VideoPrivacyBlurProcessor._();

  static final _detector = FaceDetector(
    options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate),
  );

  /// Bakes a blurred region over [sourcePath] and returns the new file's
  /// path.
  static Future<String> bake({
    required String sourcePath,
    required int sampleAtMs,
  }) async {
    final box = await _detectBlurBox(
      sourcePath: sourcePath,
      sampleAtMs: sampleAtMs,
    );

    final dir = await getTemporaryDirectory();
    final outPath =
        '${dir.path}/clipkit_privacyblur_${DateTime.now().millisecondsSinceEpoch}.mp4';
    final filter =
        '[0:v]split=2[base][blurred];'
        '[blurred]crop=${box.w}:${box.h}:${box.x}:${box.y},boxblur=20:2[blurredcrop];'
        '[base][blurredcrop]overlay=${box.x}:${box.y}[outv]';
    final command =
        '-y -i "$sourcePath" -filter_complex "$filter" -map "[outv]" '
        '-map 0:a? -c:v libx264 -preset veryfast -c:a copy "$outPath"';

    final session = await FFmpegKit.execute(command);
    final returnCode = await session.getReturnCode();
    if (!ReturnCode.isSuccess(returnCode) || !File(outPath).existsSync()) {
      throw StateError('Could not apply privacy blur to this clip.');
    }
    return outPath;
  }

  static Future<({int x, int y, int w, int h})> _detectBlurBox({
    required String sourcePath,
    required int sampleAtMs,
  }) async {
    final dir = await getTemporaryDirectory();
    final framePath =
        '${dir.path}/clipkit_privacyblur_frame_${DateTime.now().millisecondsSinceEpoch}.jpg';
    var frameWidth = 1920;
    var frameHeight = 1080;
    try {
      final command =
          '-y -ss ${(sampleAtMs / 1000).toStringAsFixed(3)} -i "$sourcePath" -vframes 1 "$framePath"';
      final session = await FFmpegKit.execute(command);
      final returnCode = await session.getReturnCode();
      if (ReturnCode.isSuccess(returnCode) && File(framePath).existsSync()) {
        final frameBytes = await File(framePath).readAsBytes();
        final codec = await ui.instantiateImageCodec(frameBytes);
        final decoded = await codec.getNextFrame();
        frameWidth = decoded.image.width;
        frameHeight = decoded.image.height;
        decoded.image.dispose();

        final faces = await _detector.processImage(
          InputImage.fromFilePath(framePath),
        );
        if (faces.isNotEmpty) {
          var largest = faces.first;
          var largestArea =
              largest.boundingBox.width * largest.boundingBox.height;
          for (final face in faces.skip(1)) {
            final area = face.boundingBox.width * face.boundingBox.height;
            if (area > largestArea) {
              largestArea = area;
              largest = face;
            }
          }
          // Expand ~20% so the blur fully covers the face, not just its
          // tightest box, then clamp inside the frame.
          final box = largest.boundingBox.inflate(largest.boundingBox.width * 0.1);
          final x = box.left.clamp(0, frameWidth - 1).round();
          final y = box.top.clamp(0, frameHeight - 1).round();
          final w = box.width.clamp(1, frameWidth - x).round();
          final h = box.height.clamp(1, frameHeight - y).round();
          return (x: x, y: y, w: w, h: h);
        }
      }
    } catch (_) {
      // Falls through to the center-box fallback below.
    } finally {
      try {
        await File(framePath).delete();
      } catch (_) {
        // Best-effort temp-file cleanup.
      }
    }

    // No face found — blur the center third of the frame as a generic,
    // always-something-happens fallback.
    final w = (frameWidth / 3).round();
    final h = (frameHeight / 3).round();
    final x = ((frameWidth - w) / 2).round();
    final y = ((frameHeight - h) / 2).round();
    return (x: x, y: y, w: w, h: h);
  }

  static Future<void> dispose() => _detector.close();
}
