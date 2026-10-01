// Detects clip boundaries that are only a cut, not a real media change.

import '../../projects/models/video_clip.dart';
import 'timeline_layout.dart';

/// How far apart two trim points may be and still count as contiguous.
const int kClipContinuityToleranceMs = 80;

/// True when [next] simply continues playing where [current] stops.
///
/// Splitting a clip — by hand, or by the hundreds when cutting on beat —
/// produces pieces that share one media file and meet end-to-start. Those
/// boundaries need no second decoder and no seek: the same player can run
/// straight through them, and only the trim bounds have to move.
///
/// Reversed pieces are excluded because each plays its own baked file, and a
/// speed change is excluded because the two pieces would need different
/// playback rates across a single uninterrupted decode.
bool clipsAreContinuous({
  required VideoClip current,
  VideoClip? next,
  int toleranceMs = kClipContinuityToleranceMs,
}) {
  if (next == null) return false;
  if (current.id == next.id) return false;
  if (current.playsReversedBake || next.playsReversedBake) return false;
  if (current.reversed || next.reversed) return false;
  if (current.playbackSourcePath != next.playbackSourcePath) return false;
  if (current.hasExportTransition) return false;

  final currentSpeed = videoClipSpeedFactor(current);
  final nextSpeed = videoClipSpeedFactor(next);
  if ((currentSpeed - nextSpeed).abs() > 0.001) return false;
  if (current.speedCurve != next.speedCurve) return false;

  final gap = next.trimStartMs - current.effectiveTrimEndMs;
  return gap.abs() <= toleranceMs;
}
