// Resolve text/sticker position when attached to a video clip's motion.

import '../../projects/models/clip_keyframe.dart';
import '../../projects/models/motion_track_point.dart';
import '../../projects/models/video_clip.dart';

/// Effective canvas transform when a layer follows [trackClipId].
class TrackedLayerTransform {
  const TrackedLayerTransform({
    required this.x,
    required this.y,
    required this.scale,
    required this.rotationDeg,
  });

  final double x;
  final double y;
  final double scale;
  final double rotationDeg;
}

/// Finds [trackClipId] in [clips], or null.
VideoClip? clipForMotionTrack(List<VideoClip> clips, String? trackClipId) {
  final id = trackClipId?.trim();
  if (id == null || id.isEmpty) return null;
  for (final clip in clips) {
    if (clip.id == id) return clip;
  }
  return null;
}

/// Linear sample of baked pose points at [timelineMs].
MotionTrackPoint? sampleMotionTrackPoints(
  List<MotionTrackPoint> points,
  int timelineMs,
) {
  if (points.isEmpty) return null;
  final sorted = [...points]..sort((a, b) => a.timeMs.compareTo(b.timeMs));
  if (timelineMs <= sorted.first.timeMs) return sorted.first;
  if (timelineMs >= sorted.last.timeMs) return sorted.last;
  for (var i = 0; i < sorted.length - 1; i++) {
    final a = sorted[i];
    final b = sorted[i + 1];
    if (timelineMs < a.timeMs || timelineMs > b.timeMs) continue;
    final span = (b.timeMs - a.timeMs).clamp(1, 1 << 30);
    final linear = (timelineMs - a.timeMs) / span;
    // Smoothstep — less robotic than raw linear between pose samples.
    final t = linear * linear * (3 - 2 * linear);
    return MotionTrackPoint(
      timeMs: timelineMs,
      x: a.x + (b.x - a.x) * t,
      y: a.y + (b.y - a.y) * t,
    );
  }
  return sorted.last;
}

/// Resolves layer transform: pose path (preferred) or clip keyframe motion.
TrackedLayerTransform resolveTrackedLayerTransform({
  required double baseX,
  required double baseY,
  required double baseScale,
  required double baseRotationDeg,
  required String? trackClipId,
  required List<VideoClip> clips,
  required int timelineMs,
  List<MotionTrackPoint> motionTrackPoints = const [],
}) {
  if (motionTrackPoints.isNotEmpty) {
    final cur = sampleMotionTrackPoints(motionTrackPoints, timelineMs);
    final first = motionTrackPoints.first;
    if (cur != null) {
      // Keep the user's placement as an offset from the first landmark sample.
      return TrackedLayerTransform(
        x: (baseX + (cur.x - first.x)).clamp(-1.0, 1.0),
        y: (baseY + (cur.y - first.y)).clamp(-1.0, 1.0),
        scale: baseScale,
        rotationDeg: baseRotationDeg,
      );
    }
  }

  final clip = clipForMotionTrack(clips, trackClipId);
  if (clip == null) {
    return TrackedLayerTransform(
      x: baseX,
      y: baseY,
      scale: baseScale,
      rotationDeg: baseRotationDeg,
    );
  }
  final local = timelineMs - clip.timelineStartMs;
  if (local < 0 || local > clip.visibleDurationMs) {
    return TrackedLayerTransform(
      x: baseX,
      y: baseY,
      scale: baseScale,
      rotationDeg: baseRotationDeg,
    );
  }
  final sample = clip.transformAt(local);
  // Neutral fallback is (0,0,1,0) — delta is the keyframed motion itself.
  final fallback = ClipTransformSample(
    x: 0,
    y: 0,
    scale: 1,
    rotationDeg: 0,
    opacity: 1,
  );
  final motion = clip.keyframes.isEmpty
      ? ClipTransformSample(
          x: clip.overlayX,
          y: clip.overlayY,
          scale: clip.overlayScale,
          rotationDeg: clip.rotation.toDouble(),
          opacity: clip.opacity,
        )
      : sample;
  // When no keyframes, only B-roll static overlay offset applies.
  final dx = clip.keyframes.isEmpty
      ? (clip.isBroll ? motion.x : 0.0)
      : motion.x - fallback.x;
  final dy = clip.keyframes.isEmpty
      ? (clip.isBroll ? motion.y : 0.0)
      : motion.y - fallback.y;
  final dScale = clip.keyframes.isEmpty ? 1.0 : motion.scale;
  final dRot = clip.keyframes.isEmpty ? 0.0 : motion.rotationDeg;

  return TrackedLayerTransform(
    x: baseX + dx,
    y: baseY + dy,
    scale: (baseScale * dScale).clamp(0.05, 8.0),
    rotationDeg: baseRotationDeg + dRot,
  );
}
