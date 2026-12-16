// Shifts text / sticker / audio overlays when a main-lane clip duration changes.

import '../../projects/models/audio_track.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../../projects/models/video_clip.dart';

/// Result of a ripple shift after a main-lane trim/pack.
class RippleOverlayResult {
  const RippleOverlayResult({
    required this.textLayers,
    required this.stickerLayers,
    required this.audioTracks,
    required this.deltaMs,
  });

  final List<TextLayer> textLayers;
  final List<StickerLayer> stickerLayers;
  final List<AudioTrack> audioTracks;
  final int deltaMs;
}

/// Computes how much the packed timeline moved after [oldEndMs] when [oldClip]
/// was replaced in a packed main-lane list.
///
/// [oldEndMs] = oldClip.timelineStartMs + oldClip.visibleDurationMs (before edit).
/// [newClips] must already be [recalculateTimelinePositions]-packed.
int rippleDeltaMs({
  required VideoClip oldClip,
  required List<VideoClip> newClips,
  required int oldEndMs,
}) {
  VideoClip? updated;
  for (final c in newClips) {
    if (c.id == oldClip.id) {
      updated = c;
      break;
    }
  }
  if (updated == null || updated.isBroll) return 0;
  final newEnd = updated.timelineStartMs + updated.visibleDurationMs;
  return newEnd - oldEndMs;
}

/// Shifts overlays/audio that start at or after [pivotMs] by [deltaMs].
RippleOverlayResult rippleOverlays({
  required List<TextLayer> textLayers,
  required List<StickerLayer> stickerLayers,
  required List<AudioTrack> audioTracks,
  required int pivotMs,
  required int deltaMs,
}) {
  if (deltaMs == 0) {
    return RippleOverlayResult(
      textLayers: textLayers,
      stickerLayers: stickerLayers,
      audioTracks: audioTracks,
      deltaMs: 0,
    );
  }
  return RippleOverlayResult(
    textLayers: [
      for (final layer in textLayers)
        if (layer.timelineStartMs >= pivotMs)
          layer.copyWith(
            timelineStartMs: (layer.timelineStartMs + deltaMs).clamp(0, 1 << 30),
          )
        else
          layer,
    ],
    stickerLayers: [
      for (final layer in stickerLayers)
        if (layer.timelineStartMs >= pivotMs)
          layer.copyWith(
            timelineStartMs: (layer.timelineStartMs + deltaMs).clamp(0, 1 << 30),
          )
        else
          layer,
    ],
    audioTracks: [
      for (final track in audioTracks)
        if (track.timelineStartMs >= pivotMs)
          track.copyWith(
            timelineStartMs: (track.timelineStartMs + deltaMs).clamp(0, 1 << 30),
          )
        else
          track,
    ],
    deltaMs: deltaMs,
  );
}

/// Convenience: ripple after replacing [oldClip] with packed [newClips].
RippleOverlayResult rippleOverlaysForClipEdit({
  required VideoClip oldClip,
  required List<VideoClip> newClips,
  required List<TextLayer> textLayers,
  required List<StickerLayer> stickerLayers,
  required List<AudioTrack> audioTracks,
}) {
  if (oldClip.isBroll) {
    return RippleOverlayResult(
      textLayers: textLayers,
      stickerLayers: stickerLayers,
      audioTracks: audioTracks,
      deltaMs: 0,
    );
  }
  final oldEnd = oldClip.timelineStartMs + oldClip.visibleDurationMs;
  VideoClip? updated;
  for (final c in newClips) {
    if (c.id == oldClip.id) {
      updated = c;
      break;
    }
  }
  if (updated == null) {
    return RippleOverlayResult(
      textLayers: textLayers,
      stickerLayers: stickerLayers,
      audioTracks: audioTracks,
      deltaMs: 0,
    );
  }
  final newEnd = updated.timelineStartMs + updated.visibleDurationMs;
  final delta = newEnd - oldEnd;
  // Shorten → pivot at newEnd (pull overlays out of the trimmed-away span).
  // Lengthen → pivot at oldEnd (push everything that followed the old edge).
  final pivot = oldEnd < newEnd ? oldEnd : newEnd;
  return rippleOverlays(
    textLayers: textLayers,
    stickerLayers: stickerLayers,
    audioTracks: audioTracks,
    pivotMs: pivot,
    deltaMs: delta,
  );
}
