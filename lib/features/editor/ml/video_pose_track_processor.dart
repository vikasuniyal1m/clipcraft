// Samples a video clip and bakes a body/hand/face motion path via ML Kit Pose.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:path_provider/path_provider.dart';

import '../../projects/models/motion_track_point.dart';

class NoPoseTrackException implements Exception {
  NoPoseTrackException([this.message = 'No body pose found to track.']);

  final String message;

  @override
  String toString() => message;
}

/// Extracts landmark centers across [sourcePath] into canvas −1…1 points.
class VideoPoseTrackProcessor {
  VideoPoseTrackProcessor._();

  // Base model: faster multi-frame bake (InShot-feel > studio accuracy).
  static final _detector = PoseDetector(
    options: PoseDetectorOptions(
      model: PoseDetectionModel.base,
      mode: PoseDetectionMode.single,
    ),
  );

  /// Bakes dense track points for [target] (`hand`/`body`/`face`).
  ///
  /// Default cadence ~150ms (up to [maxSamples]) so preview/export feel closer
  /// to continuous tracking without melting the device on long clips.
  static Future<List<MotionTrackPoint>> bakeTrack({
    required String sourcePath,
    required String target,
    required int trimStartMs,
    required int trimEndMs,
    required int timelineStartMs,
    int maxSamples = 96,
    int sampleEveryMs = 80,
  }) async {
    final span = (trimEndMs - trimStartMs).clamp(1, 1 << 30);
    final count = span < 600
        ? 6
        : (span / sampleEveryMs).ceil().clamp(8, maxSamples);
    final step = span / (count - 1);

    final points = <MotionTrackPoint>[];
    MotionTrackPoint? lastGood;

    for (var i = 0; i < count; i++) {
      final localMs =
          (trimStartMs + (step * i).round()).clamp(trimStartMs, trimEndMs - 1);
      final sample = await _sampleLandmark(
        sourcePath: sourcePath,
        sampleAtMs: localMs,
        target: target,
      );
      final timeMs = timelineStartMs + (localMs - trimStartMs);
      if (sample != null) {
        final point = MotionTrackPoint(
          timeMs: timeMs,
          x: sample.$1,
          y: sample.$2,
        );
        points.add(point);
        lastGood = point;
      } else if (lastGood != null) {
        // Hold last pose so gaps don't create teleport jumps.
        points.add(
          MotionTrackPoint(timeMs: timeMs, x: lastGood.x, y: lastGood.y),
        );
      }
    }

    if (points.isEmpty) {
      throw NoPoseTrackException(
        target == MotionTrackTargets.hand
            ? 'No hand/wrist detected in this clip.'
            : target == MotionTrackTargets.face
                ? 'No face/pose detected in this clip.'
                : 'No body pose detected in this clip.',
      );
    }

    final endMs = timelineStartMs + span;
    final last = points.last;
    if (last.timeMs < endMs - 80) {
      points.add(MotionTrackPoint(timeMs: endMs, x: last.x, y: last.y));
    }

    return _smoothPath(points);
  }

  /// Light 3-point average so baked path doesn't jitter between frames.
  static List<MotionTrackPoint> _smoothPath(List<MotionTrackPoint> raw) {
    if (raw.length < 3) return raw;
    final out = <MotionTrackPoint>[raw.first];
    for (var i = 1; i < raw.length - 1; i++) {
      final a = raw[i - 1];
      final b = raw[i];
      final c = raw[i + 1];
      out.add(
        MotionTrackPoint(
          timeMs: b.timeMs,
          x: (a.x + b.x * 2 + c.x) / 4,
          y: (a.y + b.y * 2 + c.y) / 4,
        ),
      );
    }
    out.add(raw.last);
    return out;
  }

  static Future<(double, double)?> _sampleLandmark({
    required String sourcePath,
    required int sampleAtMs,
    required String target,
  }) async {
    final dir = await getTemporaryDirectory();
    final framePath =
        '${dir.path}/clipkit_pose_track_${DateTime.now().microsecondsSinceEpoch}.jpg';
    // Faster decode: smaller JPEG for ML (pose doesn't need full res).
    final command =
        '-y -ss ${(sampleAtMs / 1000).toStringAsFixed(3)} -i "$sourcePath" '
        '-frames:v 1 -vf scale=480:-2 -q:v 5 "$framePath"';
    final session = await FFmpegKit.execute(command);
    final code = await session.getReturnCode();
    if (!ReturnCode.isSuccess(code) || !File(framePath).existsSync()) {
      return null;
    }

    try {
      final poses = await _detector.processImage(
        InputImage.fromFilePath(framePath),
      );
      if (poses.isEmpty) return null;

      final pose = poses.first;
      final xy = _pickLandmarkXy(pose, target);
      if (xy == null) return null;

      final bytes = await File(framePath).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final w = frame.image.width.toDouble().clamp(1, 1e7);
      final h = frame.image.height.toDouble().clamp(1, 1e7);
      frame.image.dispose();

      final nx = ((xy.$1 / w) * 2 - 1).clamp(-1.0, 1.0);
      final ny = ((xy.$2 / h) * 2 - 1).clamp(-1.0, 1.0);
      return (nx, ny);
    } finally {
      try {
        await File(framePath).delete();
      } catch (_) {}
    }
  }

  static (double, double)? _pickLandmarkXy(Pose pose, String target) {
    switch (target) {
      case MotionTrackTargets.hand:
        final left = pose.landmarks[PoseLandmarkType.leftWrist];
        final right = pose.landmarks[PoseLandmarkType.rightWrist];
        final pick = () {
          if (left == null && right == null) {
            return pose.landmarks[PoseLandmarkType.rightElbow] ??
                pose.landmarks[PoseLandmarkType.leftElbow];
          }
          if (left == null) return right;
          if (right == null) return left;
          return left.likelihood >= right.likelihood ? left : right;
        }();
        return pick == null ? null : (pick.x, pick.y);
      case MotionTrackTargets.face:
        final face = pose.landmarks[PoseLandmarkType.nose] ??
            pose.landmarks[PoseLandmarkType.leftEye] ??
            pose.landmarks[PoseLandmarkType.rightEye];
        return face == null ? null : (face.x, face.y);
      case MotionTrackTargets.body:
      default:
        final lh = pose.landmarks[PoseLandmarkType.leftHip];
        final rh = pose.landmarks[PoseLandmarkType.rightHip];
        if (lh != null && rh != null) {
          return ((lh.x + rh.x) / 2, (lh.y + rh.y) / 2);
        }
        final fallback =
            pose.landmarks[PoseLandmarkType.nose] ?? lh ?? rh;
        return fallback == null ? null : (fallback.x, fallback.y);
    }
  }

  static Future<void> dispose() => _detector.close();
}
