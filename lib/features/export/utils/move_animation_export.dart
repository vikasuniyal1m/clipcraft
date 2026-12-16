// Bakes TextLayer/StickerLayer in/out animations (slide/zoom/pop) into real
// FFmpeg `drawtext` x/y/fontsize expressions, evaluated per frame — the
// same mechanism already used for `enable`. Previously every animation type
// just faded in export (see the old comment this replaces: "FFmpeg drawtext
// doesn't support animated positioning easily" / "use fade as a
// placeholder") even though Flutter preview already renders real
// slide/zoom/pop motion (`editor_video_preview.dart`). This closes that gap
// for export; preview is unchanged.

/// Animated x/y/fontsize pieces for one `drawtext` fragment.
class AnimatedDrawtextPosition {
  const AnimatedDrawtextPosition({
    required this.x,
    required this.y,
    this.fontSizeExpr,
  });

  /// Value for `drawtext`'s `x=` param (no surrounding quotes).
  final String x;

  /// Value for `drawtext`'s `y=` param (no surrounding quotes).
  final String y;

  /// Value for `drawtext`'s `fontsize=` param when zoom/pop is active, or
  /// null to keep the layer's static font size.
  final String? fontSizeExpr;
}

const _slideAnimations = {'slideUp', 'slideDown', 'slideLeft', 'slideRight'};
const _scaleAnimations = {'zoom', 'pop', 'flip', 'typewriter'};

bool animatesPosition(String inAnimation, String outAnimation) =>
    _slideAnimations.contains(inAnimation) ||
    _slideAnimations.contains(outAnimation);

bool animatesScale(String inAnimation, String outAnimation) =>
    _scaleAnimations.contains(inAnimation) ||
    _scaleAnimations.contains(outAnimation);

/// [baseXPercent]/[baseYPercent] are the layer's resting position (0…100,
/// same convention as the old static `x=NN%`/`y=NN%`). Times are clip-local
/// seconds (same `t` origin as the fragment's `enable` clause).
AnimatedDrawtextPosition buildAnimatedDrawtextPosition({
  required double baseXPercent,
  required double baseYPercent,
  required int baseFontSize,
  required String inAnimation,
  required int inAnimationDurationMs,
  required String outAnimation,
  required int outAnimationDurationMs,
  required double clipLocalStartSec,
  required double clipLocalEndSec,
}) {
  final needsPosition = animatesPosition(inAnimation, outAnimation);
  final needsScale = animatesScale(inAnimation, outAnimation);
  if (!needsPosition && !needsScale) {
    return AnimatedDrawtextPosition(
      x: '${baseXPercent.round()}%',
      y: '${baseYPercent.round()}%',
    );
  }

  final inDur = (inAnimationDurationMs / 1000).clamp(0.05, 10.0);
  final outDur = (outAnimationDurationMs / 1000).clamp(0.05, 10.0);
  final start = clipLocalStartSec.toStringAsFixed(3);
  final outStart = (clipLocalEndSec - outDur).toStringAsFixed(3);
  // 0→1 over the in-animation window, 0→1 over the out-animation window.
  final inP = 'min(max((t-$start)/${inDur.toStringAsFixed(3)}\\,0)\\,1)';
  final outP =
      'min(max((t-$outStart)/${outDur.toStringAsFixed(3)}\\,0)\\,1)';

  // Percent-of-frame offsets; direction/sign mirrors the Flutter preview's
  // slide offsets (editor_video_preview.dart) so export reads the same way.
  // Leading '+' so concatenating onto the base percent below always reads
  // as valid addition (e.g. "50.00+0"), never a stray digit concat.
  var xOffset = '+0';
  var yOffset = '+0';
  switch (inAnimation) {
    case 'slideLeft':
      xOffset = '+15*(1-$inP)';
    case 'slideRight':
      xOffset = '-15*(1-$inP)';
    case 'slideUp':
      yOffset = '+15*(1-$inP)';
    case 'slideDown':
      yOffset = '-15*(1-$inP)';
  }
  switch (outAnimation) {
    case 'slideLeft':
      xOffset = '$xOffset-15*$outP';
    case 'slideRight':
      xOffset = '$xOffset+15*$outP';
    case 'slideUp':
      yOffset = '$yOffset-15*$outP';
    case 'slideDown':
      yOffset = '$yOffset+15*$outP';
  }

  final x = needsPosition
      ? "'(main_w-text_w)*(${baseXPercent.toStringAsFixed(2)}$xOffset)/100'"
      : '${baseXPercent.round()}%';
  final y = needsPosition
      ? "'(main_h-text_h)*(${baseYPercent.toStringAsFixed(2)}$yOffset)/100'"
      : '${baseYPercent.round()}%';

  String? fontSizeExpr;
  if (needsScale) {
    // zoom/pop/flip/typewriter: grow from a fraction of baseFontSize up to
    // full size during the in-animation window.
    final startFrac = switch (inAnimation) {
      'pop' => 0.5,
      'typewriter' => 0.92,
      'flip' => 0.2,
      _ => 0.15,
    };
    fontSizeExpr =
        "'$baseFontSize*($startFrac+${(1 - startFrac).toStringAsFixed(2)}*$inP)'";
  }

  return AnimatedDrawtextPosition(x: x, y: y, fontSizeExpr: fontSizeExpr);
}
