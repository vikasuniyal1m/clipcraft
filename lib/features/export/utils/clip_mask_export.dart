// FFmpeg alpha mask fragments for [VideoClip.maskShape].

import '../../projects/models/clip_mask.dart';
import '../../projects/models/video_clip.dart';

/// Appends a shape alpha mask onto an existing `-vf` chain when active.
///
/// Circle / oval / rect / linear use `geq` expressions. Heart / star fall back
/// to circle so export never drops the clip (preview still shows the true path).
String appendClipMaskFilter(String videoFilter, VideoClip clip) {
  final shape = clip.mask;
  if (!shape.isActive) return videoFilter;

  final expr = switch (shape) {
    ClipMaskShape.none => null,
    ClipMaskShape.circle =>
      "if(lte(hypot(X-W/2,Y-H/2),min(W,H)/2),255,0)",
    ClipMaskShape.oval =>
      "if(lte(hypot((X-W/2)/(W*0.43),(Y-H/2)/(H*0.36)),1),255,0)",
    ClipMaskShape.rect =>
      "if(between(X,W*0.04,W*0.96)*between(Y,H*0.04,H*0.96),255,0)",
    ClipMaskShape.linear => "if(lt(X,W*0.55),255,0)",
    ClipMaskShape.doubleLinear =>
      "if(lt(X,W*0.38)+gt(X,W*0.62),255,0)",
    // Approximate decorative shapes as circle for export honesty of "masked".
    ClipMaskShape.heart || ClipMaskShape.star =>
      "if(lte(hypot(X-W/2,Y-H/2),min(W,H)/2),255,0)",
  };
  if (expr == null) return videoFilter;

  final fragment =
      "format=rgba,geq=lum='p(X,Y)':a='$expr'";
  if (videoFilter.isEmpty) return fragment;
  return '$videoFilter,$fragment';
}
