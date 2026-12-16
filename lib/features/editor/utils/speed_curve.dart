// Video clip speed presets + named speed curves.

import 'dart:math' as math;

import '../../projects/models/video_clip.dart';

/// Constant speed chips for the video Speed panel (0.25×…4×).
const videoSpeedPresets = <double>[0.25, 0.5, 1.0, 1.5, 2.0, 4.0];

/// Named speed-curve ids stored on [VideoClip.speedCurve].
abstract final class SpeedCurveId {
  static const none = 'none';
  static const montage = 'montage';
  static const bullet = 'bullet';
  static const jumpCut = 'jumpCut';
  static const hero = 'hero';
  static const rampUp = 'rampUp';
  static const rampDown = 'rampDown';
  static const easeInOut = 'easeInOut';
  static const whip = 'whip';
  static const custom = 'custom';
}

/// One selectable speed-curve option.
class SpeedCurveSpec {
  const SpeedCurveSpec({
    required this.id,
    required this.label,
    required this.hint,
  });

  final String id;
  final String label;
  final String hint;
}

/// Curves shown under advanced Speed.
const speedCurveCatalog = <SpeedCurveSpec>[
  SpeedCurveSpec(id: SpeedCurveId.none, label: 'None', hint: 'Constant speed'),
  SpeedCurveSpec(
    id: SpeedCurveId.montage,
    label: 'Montage',
    hint: 'Slow → fast → slow',
  ),
  SpeedCurveSpec(
    id: SpeedCurveId.bullet,
    label: 'Bullet',
    hint: 'High energy pulse',
  ),
  SpeedCurveSpec(
    id: SpeedCurveId.jumpCut,
    label: 'Jump Cut',
    hint: 'Stepped speed hits',
  ),
  SpeedCurveSpec(
    id: SpeedCurveId.hero,
    label: 'Hero',
    hint: 'Cinematic slow-mo mid',
  ),
  SpeedCurveSpec(
    id: SpeedCurveId.rampUp,
    label: 'Ramp Up',
    hint: 'Slow start → fast finish',
  ),
  SpeedCurveSpec(
    id: SpeedCurveId.rampDown,
    label: 'Ramp Down',
    hint: 'Fast start → slow finish',
  ),
  SpeedCurveSpec(
    id: SpeedCurveId.easeInOut,
    label: 'Ease',
    hint: 'Gentle ease in / out',
  ),
  SpeedCurveSpec(
    id: SpeedCurveId.whip,
    label: 'Whip',
    hint: 'Hard accelerate mid-clip',
  ),
  SpeedCurveSpec(
    id: SpeedCurveId.custom,
    label: 'Custom',
    hint: 'Tune the mid peak',
  ),
];

/// Relative curve shape (≈1.0 mean). Instant speed = base × shape(t).
double speedCurveShape(
  String curveId,
  double t, {
  double customMid = 0.45,
}) {
  final p = t.clamp(0.0, 1.0);
  switch (curveId) {
    case SpeedCurveId.montage:
      return 0.55 + 0.95 * math.sin(p * math.pi);
    case SpeedCurveId.bullet:
      return 1.55 + 0.45 * math.sin(p * math.pi * 4);
    case SpeedCurveId.jumpCut:
      if (p < 0.33) return 0.75;
      if (p < 0.66) return 2.15;
      return 0.95;
    case SpeedCurveId.hero:
      return 1.35 - 0.95 * math.sin(p * math.pi);
    case SpeedCurveId.rampUp:
      return 0.45 + 1.35 * p;
    case SpeedCurveId.rampDown:
      return 1.8 - 1.35 * p;
    case SpeedCurveId.easeInOut:
      // Smoothstep around 1.0 — slower ends, slightly faster middle.
      final s = p * p * (3 - 2 * p);
      return 0.7 + 0.7 * math.sin(s * math.pi);
    case SpeedCurveId.whip:
      if (p < 0.4) return 0.55;
      if (p < 0.55) return 2.4;
      return 1.05;
    case SpeedCurveId.custom:
      final mid = customMid.clamp(0.25, 1.6);
      return 1.0 + (mid - 1.0) * math.sin(p * math.pi);
    case SpeedCurveId.none:
    default:
      return 1.0;
  }
}

/// Average of [speedCurveShape] over the clip (for timeline duration / export).
double averageSpeedCurveShape(
  String curveId, {
  double customMid = 0.45,
}) {
  if (curveId.isEmpty || curveId == SpeedCurveId.none) return 1.0;
  const n = 32;
  var sum = 0.0;
  for (var i = 0; i < n; i++) {
    sum += speedCurveShape(
      curveId,
      (i + 0.5) / n,
      customMid: customMid,
    );
  }
  return sum / n;
}

/// Constant-equivalent speed used for duration / export bake.
double videoClipAverageSpeed(VideoClip clip) {
  final base = clip.speed <= 0 ? 1.0 : clip.speed;
  final shaped = base *
      averageSpeedCurveShape(
        clip.speedCurve,
        customMid: clip.speedCurveMid,
      );
  return shaped.clamp(0.25, 4.0);
}

/// Instant playback speed at local progress (0…1) within the clip.
double videoClipInstantSpeed(VideoClip clip, double progress) {
  final base = clip.speed <= 0 ? 1.0 : clip.speed;
  final shaped = base *
      speedCurveShape(
        clip.speedCurve,
        progress,
        customMid: clip.speedCurveMid,
      );
  return shaped.clamp(0.25, 4.0);
}
