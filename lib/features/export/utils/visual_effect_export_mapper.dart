// Maps [PreviewLook.visualEffect] → export backends (PVE blur, FFmpeg filters).

import 'dart:math' as math;

import '../../projects/models/preview_look.dart';

/// Gaussian sigma used in editor preview for blur / frost effects.
const kPreviewBlurGlassSigma = 2.4;

/// Visual effects that only affect Flutter preview (no export bake yet).
///
/// Particle/overlay effects ([sparkle], [net], [confetti]) and the
/// symmetric [mirror] effect need a branching FFmpeg filtergraph
/// (`-filter_complex` with `split`/overlay) that the current per-clip
/// `-vf` chain architecture does not support; [scan] needs a per-frame
/// procedural overlay with no clean static-filter approximation. Everything
/// else now bakes into export — see [ffmpegVisualEffectFilterSuffix].
const kPreviewOnlyVisualEffects = <String>{
  'scan',
  'mirror',
  'sparkle',
  'net',
  'confetti',
};

/// Whether [effectId] is preview-only (motion / overlay FX without export path).
bool isPreviewOnlyVisualEffect(String? effectId) {
  if (effectId == null || effectId.isEmpty || effectId == 'none') {
    return false;
  }
  return kPreviewOnlyVisualEffects.contains(effectId);
}

/// Whether [look] applies a full-frame blur on export.
bool previewLookHasExportBlur(PreviewLook look) =>
    mapPreviewLookBlurSigma(look) != null;

/// Preview blur sigma for [look], or null when no blur effect is active.
double? mapPreviewLookBlurSigma(PreviewLook look) {
  return switch (look.visualEffect) {
    'blur' || 'glass' || 'soft_blur' => kPreviewBlurGlassSigma,
    _ => null,
  };
}

/// PVE [VideoRenderData.blur] intensity (native sigma = blur × 2.5).
double? mapPreviewLookToPveBlur(PreviewLook look) {
  final sigma = mapPreviewLookBlurSigma(look);
  if (sigma == null) return null;
  return sigma / 2.5;
}

/// FFmpeg video filter suffix after scale/pad for the active visual effect.
///
/// [width]/[height] are the already-scaled/padded output frame size; some
/// effects (shake/bounce/zoom) need them to keep every generated frame
/// pinned to that exact resolution so concat and overlay stacking downstream
/// keep working. [durationSec] is the clip's trimmed source duration, used
/// by time-ramped effects ([fade_out], [slow_zoom]); effects that don't need
/// it default to a safe constant so callers may omit it for those ids.
String? ffmpegVisualEffectFilterSuffix(
  PreviewLook look, {
  int width = 0,
  int height = 0,
  double durationSec = 3.0,
}) {
  final id = look.visualEffect;
  if (id == null || id.isEmpty || id == 'none') return null;
  final amp = look.visualEffectIntensity.clamp(0.0, 1.0);
  if (amp < 0.04) return null;
  final dur = durationSec > 0.2 ? durationSec : 3.0;

  switch (id) {
    case 'blur':
    case 'glass':
    case 'soft_blur':
      final sigma = (kPreviewBlurGlassSigma * amp).clamp(0.4, 24.0);
      return 'gblur=sigma=${sigma.toStringAsFixed(2)}';
    case 'noise':
    case 'grain':
      return 'noise=alls=${(18 * amp).round().clamp(2, 30)}:allf=t+u';
    case 'flash':
      return 'eq=brightness=${(0.18 * amp).toStringAsFixed(3)}:'
          'saturation=${(1 + 0.05 * amp).toStringAsFixed(3)}:'
          'contrast=${(1 + 0.05 * amp).toStringAsFixed(3)}';
    case 'light':
    case 'flare':
      return 'eq=brightness=${(0.1 * amp).toStringAsFixed(3)}:'
          'gamma=${(1 + 0.08 * amp).toStringAsFixed(3)}:'
          'saturation=${(1 + 0.12 * amp).toStringAsFixed(3)}';
    case 'rgb':
    case 'glitch':
      final r = (0.15 * amp).toStringAsFixed(3);
      return 'colorchannelmixer=rr=${1 + double.parse(r)}:rg=${(0.05 * amp).toStringAsFixed(3)}:'
          'rb=${(0.1 * amp).toStringAsFixed(3)}:gr=${(0.05 * amp).toStringAsFixed(3)}:gg=1:'
          'gb=${(0.05 * amp).toStringAsFixed(3)}:br=${(0.1 * amp).toStringAsFixed(3)}:'
          'bg=${(0.05 * amp).toStringAsFixed(3)}:bb=${(1 + 0.2 * amp).toStringAsFixed(3)}';
    case 'distortion':
    case 'warp':
      return 'lenscorrection=k1=${(-0.18 * amp).toStringAsFixed(3)}:'
          'k2=${(-0.04 * amp).toStringAsFixed(3)}';
    case 'vivid':
    case 'pop':
      return 'eq=saturation=${(1 + 0.35 * amp).toStringAsFixed(3)}:'
          'contrast=${(1 + 0.1 * amp).toStringAsFixed(3)}';
    case 'sepia':
    case 'vhs':
    case 'vintage':
      return 'colorchannelmixer=.393:.769:.189:0:.349:.686:.168:0:.272:'
          '.534:.131';
    case 'cinema':
      return 'eq=contrast=${(1 + 0.12 * amp).toStringAsFixed(3)}:'
          'saturation=${(1 - 0.08 * amp).toStringAsFixed(3)}:'
          'brightness=${(-0.04 * amp).toStringAsFixed(3)}';

    // --- Jitter effects: pad the frame, then crop a window that drifts
    // around inside the padding via a per-frame sin/cos offset, pinned
    // back to exactly width×height so concat stays consistent. ---
    case 'shake':
      return _jitterFilter(
        margin: (22 * amp).round().clamp(2, 28),
        freqX: 9.0,
        freqY: 7.0,
      );
    case 'vibrate':
      return _jitterFilter(
        margin: (10 * amp).round().clamp(2, 16),
        freqX: 16.0,
        freqY: 14.0,
      );
    case 'tremble':
      return _jitterFilter(
        margin: (6 * amp).round().clamp(2, 12),
        freqX: 22.0,
        freqY: 19.0,
      );
    case 'thrill':
      return _jitterFilter(
        margin: (16 * amp).round().clamp(2, 22),
        freqX: 11.0,
        freqY: 12.0,
      );
    case 'bounce':
      final lift = (14 * amp).round().clamp(2, 18);
      return 'pad=iw:ih+${lift * 2}:0:$lift,'
          'crop=iw:ih-${lift * 2}:0:$lift+$lift*abs(sin(2*PI*2.2*t))';

    // --- Fades: native FFmpeg fade filter. ---
    case 'fade_in':
      return 'fade=t=in:st=0:d=${math.min(0.6 * amp + 0.15, dur / 2).toStringAsFixed(2)}';
    case 'fade_out':
      final d = math.min(0.6 * amp + 0.15, dur / 2);
      final st = math.max(0.0, dur - d);
      return 'fade=t=out:st=${st.toStringAsFixed(2)}:d=${d.toStringAsFixed(2)}';
    case 'fade_blink':
      return "eq=brightness='${(0.16 * amp).toStringAsFixed(3)}*sin(2*PI*2.5*t)':eval=frame";

    // --- Zoom: scale with a per-frame expression, then crop back to the
    // fixed pixel size (scale output is always >= target, so a centered
    // crop keeps the exact output resolution). ---
    case 'zoom':
      final z = 1 + 0.12 * amp;
      return 'scale=iw*$z:ih*$z,crop=iw/$z:ih/$z';
    case 'slow_zoom':
      return _kenBurnsZoomFilter(
        width: width,
        height: height,
        dur: dur,
        zoomAmt: 0.15 * amp,
      );
    case 'ken_burns':
      return _kenBurnsPanZoomFilter(
        width: width,
        height: height,
        dur: dur,
        panX: 1,
        panY: 0.35,
        zoomAmt: 0.18 * amp,
      );
    case 'pan_left':
      return _kenBurnsPanZoomFilter(
        width: width,
        height: height,
        dur: dur,
        panX: -1,
        panY: 0,
        zoomAmt: 0.08 * amp,
      );
    case 'pan_right':
      return _kenBurnsPanZoomFilter(
        width: width,
        height: height,
        dur: dur,
        panX: 1,
        panY: 0,
        zoomAmt: 0.08 * amp,
      );
    case 'pan_up':
      return _kenBurnsPanZoomFilter(
        width: width,
        height: height,
        dur: dur,
        panX: 0,
        panY: -1,
        zoomAmt: 0.08 * amp,
      );
    case 'jump_zoom':
      return _jumpZoomFilter(width: width, height: height);
    case 'beat_zoom':
      return _beatZoomFilter(width: width, height: height);
    case 'zoom_out':
      return 'scale=iw*0.92:ih*0.92,pad=iw:ih:(ow-iw)/2:(oh-ih)/2:black';

    // --- Motion/radial blur approximations. ---
    case 'motion_blur':
      return "tmix=frames=3:weights='1 1 1'";
    case 'radial_blur':
      return 'gblur=sigma=3.2,vignette=PI/4';

    // --- Polaroid border: shrink content, pad with a cream frame
    // (thicker bottom margin, classic instant-photo look). ---
    case 'polaroid':
      if (width <= 0 || height <= 0) return null;
      return 'scale=iw*0.86:ih*0.80:force_original_aspect_ratio=decrease,'
          'pad=$width:$height:(ow-iw)/2:(oh-ih)*0.42:#FAF6EC';

    default:
      return null;
  }
}

String _jitterFilter({
  required int margin,
  required double freqX,
  required double freqY,
}) {
  final m = margin;
  return 'pad=iw+${m * 2}:ih+${m * 2}:$m:$m,'
      'crop=iw-${m * 2}:ih-${m * 2}:'
      '$m+${m - 1}*sin(2*PI*$freqX*t):$m+${m - 1}*cos(2*PI*$freqY*t)';
}

String _kenBurnsZoomFilter({
  required int width,
  required int height,
  required double dur,
  double zoomAmt = 0.15,
}) {
  final z = zoomAmt.clamp(0.02, 0.35);
  if (width <= 0 || height <= 0) {
    final f = 1 + z;
    return 'scale=iw*$f:ih*$f,crop=iw/$f:ih/$f';
  }
  final zoom = "(1+${z.toStringAsFixed(3)}*min(t/${dur.toStringAsFixed(2)}\\,1))";
  return "scale=w='iw*$zoom':h='ih*$zoom':eval=frame,crop=$width:$height";
}

/// Zoom + directional pan (Ken Burns / camera move).
String _kenBurnsPanZoomFilter({
  required int width,
  required int height,
  required double dur,
  double panX = 0,
  double panY = 0,
  double zoomAmt = 0.18,
}) {
  if (width <= 0 || height <= 0) {
    return 'scale=iw*1.12:ih*1.12,crop=iw/1.12:ih/1.12';
  }
  final d = dur.toStringAsFixed(2);
  final z = zoomAmt.toStringAsFixed(3);
  final zoom = "(1+$z*min(t/$d\\,1))";
  // Extra margin from zoom gives room to pan the crop window.
  final maxShiftX = (width * zoomAmt * 0.45).round().clamp(4, width ~/ 4);
  final maxShiftY = (height * zoomAmt * 0.45).round().clamp(4, height ~/ 4);
  final sx = (maxShiftX * panX).round();
  final sy = (maxShiftY * panY).round();
  final progress = "min(t/$d\\,1)";
  final xExpr = sx == 0
      ? '(iw-ow)/2'
      : "(iw-ow)/2+(${sx.toStringAsFixed(0)})*$progress";
  final yExpr = sy == 0
      ? '(ih-oh)/2'
      : "(ih-oh)/2+(${sy.toStringAsFixed(0)})*$progress";
  return "scale=w='iw*$zoom':h='ih*$zoom':eval=frame,"
      "crop=$width:$height:'$xExpr':'$yExpr'";
}

String _jumpZoomFilter({required int width, required int height}) {
  if (width <= 0 || height <= 0) return 'scale=iw*1.1:ih*1.1,crop=iw/1.1:ih/1.1';
  const zoom = "(if(lt(t\\,0.18)\\,1+0.14*(t/0.18)\\,1.14))";
  return "scale=w='iw*$zoom':h='ih*$zoom':eval=frame,crop=$width:$height";
}

String _beatZoomFilter({required int width, required int height}) {
  if (width <= 0 || height <= 0) return 'scale=iw*1.08:ih*1.08,crop=iw/1.08:ih/1.08';
  const zoom = '(1+0.07*abs(sin(2*PI*2*t)))';
  return "scale=w='iw*$zoom':h='ih*$zoom':eval=frame,crop=$width:$height";
}

/// Deprecated alias — prefer [ffmpegVisualEffectFilterSuffix].
String? ffmpegBlurFilterSuffix(PreviewLook look) {
  if (look.visualEffect == 'blur' ||
      look.visualEffect == 'glass' ||
      look.visualEffect == 'soft_blur') {
    return ffmpegVisualEffectFilterSuffix(look);
  }
  return null;
}

/// Scale/pad plus optional visual-effect filter for FFmpeg segment render.
///
/// [durationSec] is the clip's trimmed source duration — pass it so
/// time-ramped effects (fade out, slow zoom) scale to the right span;
/// omit it only for effects that don't need it (a safe default is used).
String buildFfmpegScalePadBlurFilter({
  required int width,
  required int height,
  required PreviewLook look,
  double durationSec = 3.0,
}) {
  var filter = 'scale=$width:$height:force_original_aspect_ratio=decrease,'
      'pad=$width:$height:(ow-iw)/2:(oh-ih)/2:black';
  final fx = ffmpegVisualEffectFilterSuffix(
    look,
    width: width,
    height: height,
    durationSec: durationSec,
  );
  if (fx != null) {
    filter = '$filter,$fx';
  }
  return filter;
}
