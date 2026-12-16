// FFmpeg helpers for [VideoClip.speed] and Smooth Slow-Mo during export.

import '../../editor/utils/slow_mo_clip_bake.dart';
import '../../editor/utils/speed_curve.dart';
import '../../projects/models/video_clip.dart';

/// Appends `setpts` so video plays at [speed]× (2.0 = twice as fast).
///
/// When [smoothSlowMo] is true and [speed] < 1.0, appends optical-flow frame
/// interpolation (`minterpolate`) at [targetFps] so slow-motion exports stay
/// silky smooth instead of duplicating frames.
String appendVideoSpeedFilter(
  String filter,
  double speed, {
  bool smoothSlowMo = false,
  int targetFps = 60,
}) {
  if ((speed - 1.0).abs() < 0.01) return filter;
  final sped = '$filter,setpts=PTS/${speed.toStringAsFixed(4)}';
  if (smoothSlowMo && speed < 0.99) {
    final interp = buildSmoothSlowMoFilter(
      targetFps: targetFps,
      highQuality: true,
    );
    return '$sped,$interp';
  }
  return sped;
}

/// Appends speed for [clip], using a piecewise `setpts` when a velocity curve
/// is active (approximates the ramp via sampled average segments).
String appendVideoClipSpeedFilter(
  String filter,
  VideoClip clip, {
  bool smoothSlowMo = false,
  int targetFps = 60,
}) {
  final curve = clip.speedCurve;
  if (curve.isEmpty || curve == SpeedCurveId.none) {
    return appendVideoSpeedFilter(
      filter,
      clip.speed <= 0 ? 1.0 : clip.speed,
      smoothSlowMo: smoothSlowMo && clip.hasActiveSmoothSlowMo,
      targetFps: targetFps,
    );
  }
  final setpts = ffmpegSpeedCurveSetpts(clip);
  if (setpts == null) {
    return appendVideoSpeedFilter(
      filter,
      videoClipAverageSpeed(clip),
      smoothSlowMo: smoothSlowMo && clip.hasActiveSmoothSlowMo,
      targetFps: targetFps,
    );
  }
  var out = '$filter,$setpts';
  if (smoothSlowMo && clip.hasActiveSmoothSlowMo) {
    out = '$out,${buildSmoothSlowMoFilter(targetFps: targetFps)}';
  }
  return out;
}

/// Piecewise-linear `setpts` approximating [clip]'s speed curve.
///
/// Samples source progress into [segments] bins and remaps PTS so early/late
/// frames spend more/less output time matching [videoClipInstantSpeed].
String? ffmpegSpeedCurveSetpts(VideoClip clip, {int segments = 6}) {
  final curve = clip.speedCurve;
  if (curve.isEmpty || curve == SpeedCurveId.none) return null;
  final n = segments.clamp(3, 12);
  final srcMs = clip.trimmedSourceDurationMs;
  if (srcMs < 120) return null;
  final srcSec = srcMs / 1000.0;

  final speeds = <double>[];
  for (var i = 0; i < n; i++) {
    speeds.add(videoClipInstantSpeed(clip, (i + 0.5) / n));
  }
  final binSrc = srcSec / n;
  final outEnds = <double>[];
  var outAcc = 0.0;
  for (var i = 0; i < n; i++) {
    outAcc += binSrc / speeds[i];
    outEnds.add(outAcc);
  }

  String mapBin(int i) {
    final srcStart = i * binSrc;
    final prevOut = i == 0 ? 0.0 : outEnds[i - 1];
    final ratio = (outEnds[i] - prevOut) / binSrc;
    return '((T-${srcStart.toStringAsFixed(4)})*'
        '${ratio.toStringAsFixed(5)}+'
        '${prevOut.toStringAsFixed(4)})/TB';
  }

  var expr = mapBin(n - 1);
  for (var i = n - 2; i >= 0; i--) {
    final srcEnd = ((i + 1) * binSrc).toStringAsFixed(4);
    expr = 'if(lt(T,$srcEnd),${mapBin(i)},$expr)';
  }
  return "setpts='$expr'";
}

/// Builds an atempo chain (each stage must stay within 0.5…2.0).
String buildAtempoChain(double speed) {
  var remaining = speed <= 0 ? 1.0 : speed;
  final stages = <String>[];
  while (remaining < 0.5 - 0.001) {
    stages.add('atempo=0.5');
    remaining /= 0.5;
  }
  while (remaining > 2.0 + 0.001) {
    stages.add('atempo=2.0');
    remaining /= 2.0;
  }
  if ((remaining - 1.0).abs() > 0.01) {
    stages.add('atempo=${remaining.toStringAsFixed(4)}');
  }
  return stages.isEmpty ? 'anull' : stages.join(',');
}

/// Audio filter for clip speed, or null when normal speed.
String? buildClipSpeedAudioFilter(double speed) {
  if ((speed - 1.0).abs() < 0.01) return null;
  return buildAtempoChain(speed);
}
