// Static-image body pose detection powered by ML Kit — bakes a skeleton
// overlay (joints + connecting bones) onto the photo, same one-shot
// bake-to-PNG pattern as the other photo ML processors.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:path_provider/path_provider.dart';

enum PoseOverlayMode { none, skeleton }

const int kPoseSkeletonColor = 0xFF00E5FF;

class NoPoseDetectedException implements Exception {
  @override
  String toString() => 'No body pose detected in the photo.';
}

/// Bone connections drawn between landmark pairs — mirrors the standard
/// MediaPipe/BlazePose skeleton wireframe.
const _kBones = <(PoseLandmarkType, PoseLandmarkType)>[
  (PoseLandmarkType.leftShoulder, PoseLandmarkType.rightShoulder),
  (PoseLandmarkType.leftShoulder, PoseLandmarkType.leftElbow),
  (PoseLandmarkType.leftElbow, PoseLandmarkType.leftWrist),
  (PoseLandmarkType.rightShoulder, PoseLandmarkType.rightElbow),
  (PoseLandmarkType.rightElbow, PoseLandmarkType.rightWrist),
  (PoseLandmarkType.leftShoulder, PoseLandmarkType.leftHip),
  (PoseLandmarkType.rightShoulder, PoseLandmarkType.rightHip),
  (PoseLandmarkType.leftHip, PoseLandmarkType.rightHip),
  (PoseLandmarkType.leftHip, PoseLandmarkType.leftKnee),
  (PoseLandmarkType.leftKnee, PoseLandmarkType.leftAnkle),
  (PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee),
  (PoseLandmarkType.rightKnee, PoseLandmarkType.rightAnkle),
  (PoseLandmarkType.nose, PoseLandmarkType.leftShoulder),
  (PoseLandmarkType.nose, PoseLandmarkType.rightShoulder),
];

class PoseDetectionProcessor {
  PoseDetectionProcessor._();

  static final _detector = PoseDetector(
    options: PoseDetectorOptions(
      model: PoseDetectionModel.accurate,
      mode: PoseDetectionMode.single,
    ),
  );

  /// Detects body pose(s) in [sourcePath] and bakes a skeleton overlay into
  /// a new PNG saved under the app's temp directory. Returns its path.
  static Future<String> bakeSkeleton(String sourcePath) async {
    final poses = await _detector.processImage(
      InputImage.fromFilePath(sourcePath),
    );
    if (poses.isEmpty) throw NoPoseDetectedException();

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

    final bonePaint = ui.Paint()
      ..color = const ui.Color(kPoseSkeletonColor)
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = width * 0.006
      ..strokeCap = ui.StrokeCap.round;
    final jointPaint = ui.Paint()..color = const ui.Color(kPoseSkeletonColor);
    final jointRadius = width * 0.009;

    for (final pose in poses) {
      for (final (startType, endType) in _kBones) {
        final start = pose.landmarks[startType];
        final end = pose.landmarks[endType];
        if (start == null || end == null) continue;
        canvas.drawLine(
          ui.Offset(start.x, start.y),
          ui.Offset(end.x, end.y),
          bonePaint,
        );
      }
      for (final landmark in pose.landmarks.values) {
        canvas.drawCircle(
          ui.Offset(landmark.x, landmark.y),
          jointRadius,
          jointPaint,
        );
      }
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
      throw StateError('Failed to encode pose skeleton overlay to PNG.');
    }

    final dir = await getTemporaryDirectory();
    final outPath =
        '${dir.path}/clipkit_pose_${DateTime.now().millisecondsSinceEpoch}.png';
    await File(outPath).writeAsBytes(byteData.buffer.asUint8List());
    return outPath;
  }

  static Future<void> dispose() => _detector.close();
}
