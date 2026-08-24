// Timeline layout helpers for sequential clip tracks.

import '../../projects/models/video_clip.dart';

/// Recomputes [VideoClip.timelineStartMs] after trim/duration changes.
List<VideoClip> recalculateTimelinePositions(List<VideoClip> clips) {
  var cursorMs = 0;
  return clips.map((clip) {
    final placed = clip.copyWith(timelineStartMs: cursorMs);
    cursorMs += placed.visibleDurationMs;
    return placed;
  }).toList();
}

/// Minimum kept duration when trimming (ms).
const int kMinTrimDurationMs = 500;

/// Clamps trim range to valid bounds for [clip].
({int startMs, int endMs}) clampTrimRange({
  required VideoClip clip,
  required int startMs,
  required int endMs,
}) {
  final maxEnd = clip.sourceDurationMs;
  var start = startMs.clamp(0, maxEnd - kMinTrimDurationMs);
  var end = endMs.clamp(start + kMinTrimDurationMs, maxEnd);
  if (end - start < kMinTrimDurationMs) {
    end = (start + kMinTrimDurationMs).clamp(0, maxEnd);
    start = (end - kMinTrimDurationMs).clamp(0, maxEnd - kMinTrimDurationMs);
  }
  return (startMs: start, endMs: end);
}

/// Formats milliseconds as `m:ss`.
String formatDurationMs(int ms) {
  final totalSeconds = ms ~/ 1000;
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}

/// Formats milliseconds as `m:ss.t` (InShot playhead).
String formatPreciseDurationMs(int ms) {
  final clamped = ms < 0 ? 0 : ms;
  final totalSeconds = clamped ~/ 1000;
  final tenths = (clamped % 1000) ~/ 100;
  final minutes = totalSeconds ~/ 60;
  final seconds = totalSeconds % 60;
  return '$minutes:${seconds.toString().padLeft(2, '0')}.$tenths';
}

/// Horizontal pixels for one second on the editor timeline.
const double kTimelinePixelsPerSecond = 56;

/// Converts a timeline duration to a track width.
///
/// Linear mapping (no min-width clamp) so clip widths always sum to the
/// track width and the ruler cannot overflow its parent.
double timelineWidthForMs(int durationMs) {
  final ms = durationMs < 0 ? 0 : durationMs;
  return (ms / 1000.0) * kTimelinePixelsPerSecond;
}

/// Maps a timeline playhead to the clip under it and that clip's source time.
({int clipIndex, int sourceMs}) clipSourceAtTimelineMs(
  List<VideoClip> clips,
  int timelineMs,
) {
  if (clips.isEmpty) return (clipIndex: 0, sourceMs: 0);
  var index = clips.length - 1;
  for (var i = 0; i < clips.length; i++) {
    final clip = clips[i];
    final end = clip.timelineStartMs + clip.visibleDurationMs;
    if (timelineMs >= clip.timelineStartMs && timelineMs < end) {
      index = i;
      break;
    }
  }
  final clip = clips[index];
  return (
    clipIndex: index,
    sourceMs: clip.trimStartMs + (timelineMs - clip.timelineStartMs),
  );
}

/// Clamps a source-file scrub position into the active trim window.
int clampScrubSourceMs({
  required int sourceMs,
  required int trimStartMs,
  required int trimEndMs,
  int durationMs = 0,
}) {
  final start = trimStartMs < 0 ? 0 : trimStartMs;
  var end = trimEndMs;
  if (end <= start) {
    end = durationMs;
  }
  if (end <= start + 1) {
    return start;
  }
  if (sourceMs < start) return start;
  if (sourceMs > end - 1) return end - 1;
  return sourceMs;
}

/// Formats a timeline tick as `mm:ss`.
String formatTimelineTick(int second) {
  final minutes = second ~/ 60;
  final secs = second % 60;
  return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
}
