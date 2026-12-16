// Match Color — copy grade from one clip onto another.

import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/video_clip.dart';

/// Copies color grade from [source] onto [target], keeping [target]'s identity
/// fields that are not part of a "look match" (none — full filter state).
///
/// Preserves nothing from target filter except when [keepLut] is true and the
/// source has no LUT (then target LUT stays).
ClipFilterState matchColorFilter({
  required ClipFilterState source,
  required ClipFilterState target,
  bool keepTargetLutIfSourceEmpty = true,
}) {
  final sourceLut = source.lutPath?.trim();
  final hasSourceLut = sourceLut != null && sourceLut.isNotEmpty;
  if (keepTargetLutIfSourceEmpty && !hasSourceLut && target.lutPath != null) {
    return source.copyWith(lutPath: target.lutPath);
  }
  return source;
}

/// Applies [matchColorFilter] using clips by id. Returns null if either missing.
VideoClip? matchClipColor({
  required List<VideoClip> clips,
  required String targetClipId,
  required String sourceClipId,
}) {
  if (targetClipId == sourceClipId) return null;
  final targetIndex = clips.indexWhere((c) => c.id == targetClipId);
  final sourceIndex = clips.indexWhere((c) => c.id == sourceClipId);
  if (targetIndex < 0 || sourceIndex < 0) return null;
  final target = clips[targetIndex];
  final source = clips[sourceIndex];
  return target.copyWith(
    filter: matchColorFilter(source: source.filter, target: target.filter),
  );
}
