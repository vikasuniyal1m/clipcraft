// Compound / nested sequence helpers.

import '../../projects/models/editor_project.dart';
import '../../projects/models/video_clip.dart';

/// Marks [clip] as a nested sequence pointing at [nestedProjectId].
VideoClip asNestedSequenceClip({
  required VideoClip clip,
  required String nestedProjectId,
}) {
  return clip.copyWith(nestedProjectId: nestedProjectId);
}

/// Flattens nested project clips into the parent timeline at [host] start.
///
/// When [nested] is null / empty, returns [host] unchanged in a one-item list.
List<VideoClip> expandNestedSequence({
  required VideoClip host,
  EditorProject? nested,
}) {
  if (!host.isNestedSequence || nested == null || nested.videoClips.isEmpty) {
    return [host];
  }
  final offset = host.timelineStartMs;
  return [
    for (final child in nested.videoClips)
      child.copyWith(
        id: VideoClip.newId(),
        timelineStartMs: offset + child.timelineStartMs,
        clearNestedProjectId: true,
        lane: host.lane > 0 ? host.lane : child.lane,
      ),
  ];
}

/// Expands every nested host in [clips] using [resolveNested].
List<VideoClip> expandAllNestedSequences({
  required List<VideoClip> clips,
  required EditorProject? Function(String nestedProjectId) resolveNested,
}) {
  final out = <VideoClip>[];
  for (final clip in clips) {
    if (!clip.isNestedSequence) {
      out.add(clip);
      continue;
    }
    final nested = resolveNested(clip.nestedProjectId!.trim());
    out.addAll(expandNestedSequence(host: clip, nested: nested));
  }
  return out;
}
