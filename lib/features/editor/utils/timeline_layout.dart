// Timeline layout helpers for sequential clip tracks.

import '../../projects/models/audio_track.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../../projects/models/video_clip.dart';

/// Music volume while a voiceover is talking (auto-duck).
const double kVoiceoverDuckFactor = 0.28;

/// Preview BGM free-runs unless it drifts this far from the video clock (ms).
const int kPreviewAudioDriftMs = 280;

/// Minimum gap between drift seeks while playing, so we don't chop the audio.
const int kPreviewAudioSeekCooldownMs = 500;

/// True when preview audio should hard-seek instead of free-running.
bool previewAudioNeedsSeek({
  required int driftMs,
  required bool playing,
  required bool scrubbing,
  required bool forceSeek,
  required int nowMs,
  int lastSeekMs = 0,
}) {
  if (forceSeek || scrubbing) return true;
  if (!playing) return false;
  if (driftMs < kPreviewAudioDriftMs) return false;
  return nowMs - lastSeekMs >= kPreviewAudioSeekCooldownMs;
}

/// End of the video lane (loop-to-end target).
int videoTimelineEndMs(List<VideoClip> clips) {
  var maxMs = 0;
  for (final clip in clips) {
    final end = clip.timelineStartMs + clip.visibleDurationMs;
    if (end > maxMs) maxMs = end;
  }
  return maxMs;
}

/// How long [track] occupies the timeline, including loop-to-video-end.
int audioTimelineSpanMs(AudioTrack track, {required int videoEndMs}) {
  final cycle = track.visibleDurationMs;
  if (!track.loop || videoEndMs <= 0) return cycle;
  final remain = videoEndMs - track.timelineStartMs;
  if (remain <= cycle) return cycle;
  return remain;
}

/// Voiceover windows used to duck music (lane 1, audible).
List<({int startMs, int endMs})> voiceoverDuckWindows(List<AudioTrack> tracks) {
  final windows = <({int startMs, int endMs})>[];
  for (final track in tracks) {
    if (track.lane != 1 || track.muted || track.visibleDurationMs <= 0) {
      continue;
    }
    if (track.volume <= 0.001) continue;
    final start = track.timelineStartMs < 0 ? 0 : track.timelineStartMs;
    windows.add((startMs: start, endMs: start + track.visibleDurationMs));
  }
  return windows;
}

/// True when [timelineMs] sits inside any voiceover window.
bool timelineHasVoiceover({
  required List<({int startMs, int endMs})> windows,
  required int timelineMs,
}) {
  for (final window in windows) {
    if (timelineMs >= window.startMs && timelineMs < window.endMs) {
      return true;
    }
  }
  return false;
}

/// Recomputes [VideoClip.timelineStartMs] after trim/duration changes.
///
/// Only main-lane clips (`lane == 0`) are packed end-to-end. B-roll /
/// overlay clips keep their free [VideoClip.timelineStartMs].
List<VideoClip> recalculateTimelinePositions(List<VideoClip> clips) {
  var cursorMs = 0;
  final packedMainById = <String, VideoClip>{};
  for (final clip in clips) {
    if (clip.isBroll) continue;
    final placed = clip.copyWith(timelineStartMs: cursorMs);
    packedMainById[clip.id] = placed;
    cursorMs += placed.visibleDurationMs;
  }
  return [
    for (final clip in clips)
      if (clip.isBroll) clip else (packedMainById[clip.id] ?? clip),
  ];
}

/// Minimum kept duration when trimming (ms).
const int kMinTrimDurationMs = 500;

/// Clamps trim range to valid bounds for [clip], safely handling short clips
/// shorter than [kMinTrimDurationMs].
({int startMs, int endMs}) clampTrimRange({
  required VideoClip clip,
  required int startMs,
  required int endMs,
}) {
  final maxEnd = clip.sourceDurationMs < 0 ? 0 : clip.sourceDurationMs;
  final minKeep = maxEnd < kMinTrimDurationMs ? maxEnd : kMinTrimDurationMs;
  final maxStart = maxEnd - minKeep;
  var start = startMs.clamp(0, maxStart);
  var end = endMs.clamp(start + minKeep, maxEnd);
  if (end - start < minKeep) {
    end = (start + minKeep).clamp(0, maxEnd);
    start = (end - minKeep).clamp(0, maxStart);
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

/// Horizontal pixels for one second on the editor timeline (default 1× zoom).
const double kTimelinePixelsPerSecond = 56;

/// Minimum pinch-to-zoom scale factor on the timeline.
const double kTimelineMinZoom = 0.4;

/// Maximum pinch-to-zoom scale factor on the timeline.
const double kTimelineMaxZoom = 3.0;

/// Effective pixels-per-second for a timeline [zoom] multiplier.
double timelinePixelsPerSecondForZoom(double zoom) {
  final clamped = zoom.clamp(kTimelineMinZoom, kTimelineMaxZoom);
  return kTimelinePixelsPerSecond * clamped;
}

/// Height of the playhead / total-duration label under the timeline lanes.
const double kTimeLabelBarHeight = 18;

/// Height the timeline lanes may occupy inside a dock of [maxHeight].
///
/// [laneHeight] is what the lanes want. A tall tool panel can leave less than
/// that, so whatever remains after the time label is a hard ceiling — shrinking
/// the lanes is better than overflowing the dock. Pass an infinite [maxHeight]
/// when the dock is unconstrained.
double timelineTracksHeight({
  required double laneHeight,
  required double maxHeight,
  double timeLabelHeight = kTimeLabelBarHeight,
}) {
  if (!maxHeight.isFinite) return laneHeight;
  final available = maxHeight - timeLabelHeight;
  if (available <= 0) return 0;
  return laneHeight < available ? laneHeight : available;
}

/// Converts a timeline duration to a track width.
///
/// Linear mapping (no min-width clamp) so clip widths always sum to the
/// track width and the ruler cannot overflow its parent.
double timelineWidthForMs(
  int durationMs, {
  double pixelsPerSecond = kTimelinePixelsPerSecond,
}) {
  final ms = durationMs < 0 ? 0 : durationMs;
  return (ms / 1000.0) * pixelsPerSecond;
}

/// Clamps an audio clip's timeline start so it cannot begin before 0.
int clampAudioTimelineStartMs(int startMs) => startMs < 0 ? 0 : startMs;

/// Magnetic snap threshold (ms) for timeline drag (soft — free drag still easy).
const int kTimelineSnapThresholdMs = 50;

/// Snaps [candidateMs] to the nearest target within [kTimelineSnapThresholdMs].
int snapTimelineMs(int candidateMs, Iterable<int> targets) {
  var best = candidateMs;
  var bestDist = kTimelineSnapThresholdMs + 1;
  for (final t in targets) {
    final d = (candidateMs - t).abs();
    if (d < bestDist) {
      bestDist = d;
      best = t;
    }
  }
  return best < 0 ? 0 : best;
}

/// Converts a horizontal pixel delta to timeline milliseconds.
int timelineMsForPixelDelta(
  double dx, {
  double pixelsPerSecond = kTimelinePixelsPerSecond,
}) {
  return (dx / pixelsPerSecond * 1000).round();
}

/// Playback speed factor for [clip] (1.0 = normal), including curve average.
double videoClipSpeedFactor(VideoClip clip) {
  // Lazy import path: use clip.visibleDurationMs inverse when possible.
  final span = clip.trimmedSourceDurationMs;
  if (span <= 0) return 1.0;
  final visible = clip.visibleDurationMs;
  if (visible <= 0) return 1.0;
  return (span / visible).clamp(0.25, 4.0);
}

/// Maps a video clip's source-file position to global timeline time.
int videoSourceToTimelineMs({
  required VideoClip clip,
  required int sourceMs,
}) {
  final speed = videoClipSpeedFactor(clip);
  if (clip.playsTrimmedBake) {
    return clip.timelineStartMs + (sourceMs / speed).round();
  }
  final localSource = sourceMs - clip.trimStartMs;
  return clip.timelineStartMs + (localSource / speed).round();
}

/// Source-file time for a video clip at a global timeline position.
int videoSourceMsAtTimeline({
  required VideoClip clip,
  required int timelineMs,
}) {
  final speed = videoClipSpeedFactor(clip);
  final localVisible = timelineMs - clip.timelineStartMs;
  if (clip.playsTrimmedBake) {
    return (localVisible * speed).round().clamp(0, clip.trimmedSourceDurationMs);
  }
  return clip.trimStartMs + (localVisible * speed).round();
}

/// Source in-point where an outgoing transition window begins.
int clipTransitionSourceStartMs({
  required VideoClip clip,
  required int windowMs,
}) {
  final speed = videoClipSpeedFactor(clip);
  if (clip.playsTrimmedBake) {
    return clip.trimmedSourceDurationMs - (windowMs * speed).round();
  }
  return clip.effectiveTrimEndMs - (windowMs * speed).round();
}

/// Pixel geometry for an audio clip on the shared timeline scale.
({double leftPx, double widthPx, int startMs, int endMs}) audioTimelineGeometry({
  required int timelineStartMs,
  required int visibleDurationMs,
}) {
  final startMs = clampAudioTimelineStartMs(timelineStartMs);
  final durationMs = visibleDurationMs < 0 ? 0 : visibleDurationMs;
  return (
    leftPx: timelineWidthForMs(startMs),
    widthPx: timelineWidthForMs(durationMs),
    startMs: startMs,
    endMs: startMs + durationMs,
  );
}

/// Start time for a newly added audio clip: immediately after existing clips.
int nextAudioTimelineStartMs(List<AudioTrack> tracks) {
  var endMs = 0;
  for (final track in tracks) {
    final start = clampAudioTimelineStartMs(track.timelineStartMs);
    final duration = track.visibleDurationMs < 0 ? 0 : track.visibleDurationMs;
    final end = start + duration;
    if (end > endMs) endMs = end;
  }
  return endMs;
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
    sourceMs: videoSourceMsAtTimeline(clip: clip, timelineMs: timelineMs),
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

/// Clamps an audio trim window in source milliseconds.
({int startMs, int endMs}) clampAudioTrimRange({
  required AudioTrack track,
  required int startMs,
  required int endMs,
}) {
  final maxEnd = track.sourceDurationMs;
  var start = startMs.clamp(0, maxEnd - kMinTrimDurationMs);
  var end = endMs.clamp(start + kMinTrimDurationMs, maxEnd);
  if (end - start < kMinTrimDurationMs) {
    end = (start + kMinTrimDurationMs).clamp(0, maxEnd);
    start = (end - kMinTrimDurationMs).clamp(0, maxEnd - kMinTrimDurationMs);
  }
  return (startMs: start, endMs: end);
}

/// Allowed clip speed presets (shared by video + audio speed panels).
const audioSpeedPresets = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

/// Overlapping audio clips at [timelineMs] (list order).
List<AudioTrack> audioTracksAtTimeline({
  required List<AudioTrack> tracks,
  required int timelineMs,
  int videoEndMs = 0,
}) {
  final matches = <AudioTrack>[];
  for (final track in tracks) {
    final start = track.timelineStartMs;
    final end = start + audioTimelineSpanMs(track, videoEndMs: videoEndMs);
    if (timelineMs >= start && timelineMs < end) {
      matches.add(track);
    }
  }
  return matches;
}

/// Overlapping audio clip at [timelineMs], or null. Last list entry wins.
AudioTrack? audioTrackAtTimeline({
  required List<AudioTrack> tracks,
  required int timelineMs,
  int? lane,
  int videoEndMs = 0,
}) {
  final matches = audioTracksAtTimeline(
    tracks: tracks,
    timelineMs: timelineMs,
    videoEndMs: videoEndMs,
  );
  if (matches.isEmpty) return null;
  if (lane != null) {
    final laneMatches = matches.where((t) => t.lane == lane);
    return laneMatches.isEmpty ? null : laneMatches.last;
  }
  return matches.last;
}

/// Removes the middle source range [[cutStartSourceMs], [cutEndSourceMs]) and
/// returns the kept left + right halves, or null if either side is too short.
({VideoClip left, VideoClip right})? cutOutMiddleOfClip({
  required VideoClip clip,
  required int cutStartSourceMs,
  required int cutEndSourceMs,
}) {
  final trimStart = clip.trimStartMs;
  final trimEnd = clip.effectiveTrimEndMs;
  var cutStart = cutStartSourceMs.clamp(trimStart, trimEnd);
  var cutEnd = cutEndSourceMs.clamp(trimStart, trimEnd);
  if (cutEnd < cutStart) {
    final tmp = cutStart;
    cutStart = cutEnd;
    cutEnd = tmp;
  }
  if (cutEnd - cutStart < kMinTrimDurationMs) return null;
  if (cutStart - trimStart < kMinTrimDurationMs) return null;
  if (trimEnd - cutEnd < kMinTrimDurationMs) return null;

  final left = clip.copyWith(
    trimEndMs: cutStart,
    clearReversedCachePath: true,
  );
  final right = clip.copyWith(
    id: VideoClip.newId(),
    trimStartMs: cutEnd,
    timelineStartMs: clip.timelineStartMs + left.visibleDurationMs,
    clearReversedCachePath: true,
    markers: const [],
  );
  return (left: left, right: right);
}

/// Splits [clip] at [playheadTimelineMs], or null if the cut is invalid.
({VideoClip left, VideoClip right})? splitVideoClipAtPlayhead({
  required VideoClip clip,
  required int playheadTimelineMs,
}) {
  final start = clip.timelineStartMs;
  final end = start + clip.visibleDurationMs;
  if (playheadTimelineMs <= start || playheadTimelineMs >= end) {
    return null;
  }
  final rawCut = videoSourceMsAtTimeline(
    clip: clip,
    timelineMs: playheadTimelineMs,
  );
  // Reverse bake positions are 0…span; map back onto the original trim window.
  final mappedCut = clip.playsTrimmedBake
      ? clip.effectiveTrimEndMs - rawCut
      : rawCut;
  final sourceCut = mappedCut.clamp(
    clip.trimStartMs + 1,
    clip.effectiveTrimEndMs - 1,
  );
  if (sourceCut - clip.trimStartMs < kMinTrimDurationMs ||
      clip.effectiveTrimEndMs - sourceCut < kMinTrimDurationMs) {
    return null;
  }
  // Markers / chapter cues are stored in visible (timeline-local) ms — same
  // space as addClipMarker — not source-trim ms. Using sourceLocal here
  // mis-splits markers when speed ≠ 1.
  final leftVisibleEnd =
      (playheadTimelineMs - start).clamp(0, clip.visibleDurationMs);
  final leftMarkers = [
    for (final m in clip.markers)
      if (m.timeMs >= 0 && m.timeMs < leftVisibleEnd) m,
  ];
  final rightMarkers = [
    for (final m in clip.markers)
      if (m.timeMs >= leftVisibleEnd)
        m.copyWith(timeMs: m.timeMs - leftVisibleEnd),
  ];
  final left = clip.copyWith(
    trimEndMs: sourceCut,
    clearReversedCachePath: true,
    markers: leftMarkers,
  );
  final right = clip.copyWith(
    id: VideoClip.newId(),
    trimStartMs: sourceCut,
    timelineStartMs: playheadTimelineMs,
    clearReversedCachePath: true,
    markers: rightMarkers,
  );
  return (left: left, right: right);
}

/// Next sequential video clip index, or null at the end of the timeline.
int? nextVideoClipIndex({
  required List<VideoClip> clips,
  required int currentIndex,
}) {
  if (clips.isEmpty || currentIndex < 0 || currentIndex >= clips.length - 1) {
    return null;
  }
  return currentIndex + 1;
}

  /// Source millisecond at [timelineMs], wrapping when [AudioTrack.loop] is on.
int audioSourceMsAtTimeline({
  required AudioTrack track,
  required int timelineMs,
}) {
  final speed = track.speed <= 0 ? 1.0 : track.speed;
  final localVisible = timelineMs - track.timelineStartMs;
  if (localVisible < 0) return track.trimStartMs;
  final span = track.trimmedSourceDurationMs;
  if (span <= 0) return track.trimStartMs;
  var sourceOffset = (localVisible * speed).round();
  if (track.loop) {
    sourceOffset = sourceOffset % span;
  }
  return track.trimStartMs + sourceOffset;
}

/// Splits [track] at [playheadTimelineMs], or null if the cut is invalid.
({AudioTrack left, AudioTrack right})? splitAudioTrackAtPlayhead({
  required AudioTrack track,
  required int playheadTimelineMs,
}) {
  final start = track.timelineStartMs;
  final end = start + track.visibleDurationMs;
  if (playheadTimelineMs <= start || playheadTimelineMs >= end) {
    return null;
  }
  final sourceCut = audioSourceMsAtTimeline(
    track: track,
    timelineMs: playheadTimelineMs,
  ).clamp(track.trimStartMs + 1, track.effectiveTrimEndMs - 1);
  if (sourceCut - track.trimStartMs < kMinTrimDurationMs ||
      track.effectiveTrimEndMs - sourceCut < kMinTrimDurationMs) {
    return null;
  }
  final left = track.copyWith(
    trimEndMs: sourceCut,
    fadeOutMs: 0,
  );
  final right = track.copyWith(
    id: AudioTrack.newId(),
    trimStartMs: sourceCut,
    timelineStartMs: playheadTimelineMs,
    fadeInMs: 0,
  );
  return (left: left, right: right);
}

/// Adjusts the in-point while keeping the clip's right edge aligned.
({int trimStartMs, int trimEndMs, int timelineStartMs}) audioTrimByStartHandle({
  required AudioTrack track,
  required int trimStartMs,
  required int trimEndMs,
  required int timelineStartMs,
  required int deltaTimelineMs,
}) {
  final speed = track.speed <= 0 ? 1.0 : track.speed;
  final minVisible = (kMinTrimDurationMs / speed).ceil().clamp(1, 1 << 30);
  final rightEdge =
      timelineStartMs + ((trimEndMs - trimStartMs) / speed).round();
  final nextStart = clampAudioTimelineStartMs(
    (timelineStartMs + deltaTimelineMs).clamp(0, rightEdge - minVisible),
  );
  final nextVisible = (rightEdge - nextStart).clamp(minVisible, 1 << 30);
  final nextTrimStart = trimEndMs - (nextVisible * speed).round();
  final clamped = clampAudioTrimRange(
    track: track,
    startMs: nextTrimStart,
    endMs: trimEndMs,
  );
  return (
    trimStartMs: clamped.startMs,
    trimEndMs: clamped.endMs,
    timelineStartMs: nextStart,
  );
}

/// Adjusts the out-point while keeping the clip's left edge aligned.
({int trimStartMs, int trimEndMs, int timelineStartMs}) audioTrimByEndHandle({
  required AudioTrack track,
  required int trimStartMs,
  required int trimEndMs,
  required int timelineStartMs,
  required int deltaTimelineMs,
}) {
  final speed = track.speed <= 0 ? 1.0 : track.speed;
  final visible = ((trimEndMs - trimStartMs) / speed).round();
  final nextVisible = (visible + deltaTimelineMs).clamp(1, 1 << 30);
  final nextTrimEnd = trimStartMs + (nextVisible * speed).round();
  final clamped = clampAudioTrimRange(
    track: track,
    startMs: trimStartMs,
    endMs: nextTrimEnd,
  );
  return (
    trimStartMs: clamped.startMs,
    trimEndMs: clamped.endMs,
    timelineStartMs: clampAudioTimelineStartMs(timelineStartMs),
  );
}

/// Envelope volume 0…1 for [track] at a global timeline time.
double audioPlaybackVolumeAtTimeline({
  required AudioTrack track,
  required int timelineMs,
  int videoEndMs = 0,
  bool duckUnderVoiceover = false,
}) {
  if (track.muted) return 0;
  var vol = track.volume.clamp(0.0, 1.0);
  final visible = audioTimelineSpanMs(track, videoEndMs: videoEndMs);
  if (visible <= 0) return 0;
  final local = timelineMs - track.timelineStartMs;
  if (local < 0 || local >= visible) return 0;
  final cycle = track.visibleDurationMs;
  var fadeIn = track.fadeInMs < 0 ? 0 : track.fadeInMs;
  var fadeOut = track.fadeOutMs < 0 ? 0 : track.fadeOutMs;
  if (fadeIn + fadeOut > cycle && cycle > 0) {
    final scale = cycle / (fadeIn + fadeOut);
    fadeIn = (fadeIn * scale).floor();
    fadeOut = (fadeOut * scale).floor();
  }
  final cycleLocal = track.loop && cycle > 0 ? local % cycle : local;
  if (fadeIn > 0 && cycleLocal < fadeIn) {
    vol *= cycleLocal / fadeIn;
  }
  final outStart = cycle - fadeOut;
  if (fadeOut > 0 && cycleLocal > outStart) {
    final remain = cycle - cycleLocal;
    vol *= remain <= 0 ? 0.0 : remain / fadeOut;
  }
  if (duckUnderVoiceover && track.lane != 1) {
    vol *= kVoiceoverDuckFactor;
  }
  if (vol.isNaN || vol.isInfinite) return 0;
  return vol.clamp(0.0, 1.0);
}

/// Formats a timeline tick as `mm:ss`.
String formatTimelineTick(int second) {
  final minutes = second ~/ 60;
  final secs = second % 60;
  return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
}

/// Pixel geometry for a text clip on the shared timeline scale.
({double leftPx, double widthPx, int startMs, int endMs}) textTimelineGeometry({
  required int timelineStartMs,
  required int visibleDurationMs,
}) {
  final startMs = clampAudioTimelineStartMs(timelineStartMs);
  final durationMs = visibleDurationMs < 0 ? 0 : visibleDurationMs;
  return (
    leftPx: timelineWidthForMs(startMs),
    widthPx: timelineWidthForMs(durationMs),
    startMs: startMs,
    endMs: startMs + durationMs,
  );
}

/// Clamps a text clip's timeline start so it cannot begin before 0.
int clampTextTimelineStartMs(int startMs) => startMs < 0 ? 0 : startMs;

/// Adjusts the in-point while keeping the clip's right edge aligned for text.
({int trimStartMs, int trimEndMs, int timelineStartMs}) textTrimByStartHandle({
  required TextLayer layer,
  required int trimStartMs,
  required int trimEndMs,
  required int timelineStartMs,
  required int deltaTimelineMs,
}) {
  const minVisible = 500; // Minimum visible duration in ms
  final rightEdge = timelineStartMs + (trimEndMs - trimStartMs);
  final nextStart = clampTextTimelineStartMs(
    (timelineStartMs + deltaTimelineMs).clamp(0, rightEdge - minVisible),
  );
  final nextVisible = (rightEdge - nextStart).clamp(minVisible, 1 << 30);
  final nextTrimStart = trimEndMs - nextVisible;
  final clampedStart = nextTrimStart.clamp(0, layer.durationMs - minVisible);
  final clampedEnd = trimEndMs.clamp(clampedStart + minVisible, layer.durationMs);
  return (
    trimStartMs: clampedStart,
    trimEndMs: clampedEnd,
    timelineStartMs: nextStart,
  );
}

/// Adjusts the out-point while keeping the clip's left edge aligned for text.
({int trimStartMs, int trimEndMs, int timelineStartMs}) textTrimByEndHandle({
  required TextLayer layer,
  required int trimStartMs,
  required int trimEndMs,
  required int timelineStartMs,
  required int deltaTimelineMs,
}) {
  const minVisible = 500; // Minimum visible duration in ms
  final visible = trimEndMs - trimStartMs;
  final nextVisible = (visible + deltaTimelineMs).clamp(minVisible, 1 << 30);
  final nextTrimEnd = trimStartMs + nextVisible;
  final clampedStart = trimStartMs.clamp(0, layer.durationMs - minVisible);
  final clampedEnd = nextTrimEnd.clamp(clampedStart + minVisible, layer.durationMs);
  return (
    trimStartMs: clampedStart,
    trimEndMs: clampedEnd,
    timelineStartMs: clampTextTimelineStartMs(timelineStartMs),
  );
}

/// Pixel geometry for a sticker clip on the shared timeline scale.
({double leftPx, double widthPx, int startMs, int endMs}) stickerTimelineGeometry({
  required int timelineStartMs,
  required int visibleDurationMs,
}) {
  final startMs = clampStickerTimelineStartMs(timelineStartMs);
  final durationMs = visibleDurationMs < 0 ? 0 : visibleDurationMs;
  return (
    leftPx: timelineWidthForMs(startMs),
    widthPx: timelineWidthForMs(durationMs),
    startMs: startMs,
    endMs: startMs + durationMs,
  );
}

/// Clamps a sticker clip's timeline start so it cannot begin before 0.
int clampStickerTimelineStartMs(int startMs, {int? maxStartMs}) {
  if (startMs < 0) return 0;
  if (maxStartMs == null) return startMs;
  final maxStart = maxStartMs < 0 ? 0 : maxStartMs;
  return startMs > maxStart ? maxStart : startMs;
}

/// True when [timelineMs] falls inside the sticker's visible span.
bool stickerVisibleAtTimeline({
  required StickerLayer layer,
  required int timelineMs,
}) {
  final start = layer.timelineStartMs;
  final end = start + layer.visibleDurationMs;
  return timelineMs >= start && timelineMs < end;
}

({int trimStartMs, int trimEndMs, int timelineStartMs, int durationMs})
    stickerTrimByStartHandle({
  required StickerLayer layer,
  required int trimStartMs,
  required int trimEndMs,
  required int timelineStartMs,
  required int deltaTimelineMs,
  int projectDurationMs = 0,
}) {
  const minVisible = kMinTrimDurationMs;
  final visible = (trimEndMs - trimStartMs).clamp(minVisible, 1 << 30);
  final rightEdge = timelineStartMs + visible;
  var nextStart = clampStickerTimelineStartMs(timelineStartMs + deltaTimelineMs);
  final maxStart = rightEdge - minVisible;
  if (nextStart > maxStart) nextStart = maxStart;
  if (nextStart < 0) nextStart = 0;
  var nextVisible = rightEdge - nextStart;
  if (projectDurationMs > 0 && nextStart + nextVisible > projectDurationMs) {
    nextVisible = (projectDurationMs - nextStart).clamp(minVisible, 1 << 30);
    nextStart = (rightEdge - nextVisible).clamp(0, maxStart);
    nextVisible = rightEdge - nextStart;
  }
  if (nextVisible < minVisible) {
    nextVisible = minVisible;
    nextStart = rightEdge - nextVisible;
    if (nextStart < 0) nextStart = 0;
  }
  return (
    trimStartMs: 0,
    trimEndMs: nextVisible,
    timelineStartMs: nextStart,
    durationMs: nextVisible,
  );
}

({int trimStartMs, int trimEndMs, int timelineStartMs, int durationMs})
    stickerTrimByEndHandle({
  required StickerLayer layer,
  required int trimStartMs,
  required int trimEndMs,
  required int timelineStartMs,
  required int deltaTimelineMs,
  int projectDurationMs = 0,
}) {
  const minVisible = kMinTrimDurationMs;
  final visible = (trimEndMs - trimStartMs).clamp(minVisible, 1 << 30);
  var nextVisible = visible + deltaTimelineMs;
  if (nextVisible < minVisible) nextVisible = minVisible;
  final start = clampStickerTimelineStartMs(timelineStartMs);
  var nextEnd = start + nextVisible;
  if (projectDurationMs > 0 && nextEnd > projectDurationMs) {
    nextEnd = projectDurationMs;
    nextVisible = nextEnd - start;
    if (nextVisible < minVisible) nextVisible = minVisible;
  }
  return (
    trimStartMs: 0,
    trimEndMs: nextVisible,
    timelineStartMs: start,
    durationMs: nextVisible,
  );
}
