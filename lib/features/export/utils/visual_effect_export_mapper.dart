// Maps [PreviewLook.visualEffect] → export backends (PVE blur, FFmpeg filters).

import '../../projects/models/preview_look.dart';

/// Gaussian sigma used in editor preview for blur / frost effects.
const kPreviewBlurGlassSigma = 2.4;

/// Visual effects that only affect Flutter preview (no export bake yet).
const kPreviewOnlyVisualEffects = <String>{
  'shake',
  'vibrate',
  'tremble',
  'thrill',
  'bounce',
  'scan',
  'mirror',
  'polaroid',
  'sparkle',
  'net',
  'confetti',
  'fade_in',
  'fade_out',
  'fade_blink',
  'slow_zoom',
  'jump_zoom',
  'zoom_out',
  'beat_zoom',
  'motion_blur',
  'radial_blur',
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
String? ffmpegVisualEffectFilterSuffix(PreviewLook look) {
  final id = look.visualEffect;
  if (id == null || id.isEmpty || id == 'none') return null;

  return switch (id) {
    'blur' || 'glass' || 'soft_blur' =>
      'gblur=sigma=${kPreviewBlurGlassSigma.toStringAsFixed(2)}',
    'noise' || 'grain' => 'noise=alls=18:allf=t+u',
    'flash' => 'eq=brightness=0.18:saturation=1.05:contrast=1.05',
    'light' || 'flare' => 'eq=brightness=0.1:gamma=1.08:saturation=1.12',
    'rgb' || 'glitch' =>
      'colorchannelmixer=rr=1.15:rg=0.05:rb=0.1:gr=0.05:gg=1:gb=0.05:br=0.1:bg=0.05:bb=1.2',
    'zoom' || 'slow_zoom' => 'scale=iw*1.12:ih*1.12,crop=iw/1.12:ih/1.12',
    'zoom_out' => 'scale=iw*0.92:ih*0.92,pad=iw:ih:(ow-iw)/2:(oh-ih)/2:black',
    'distortion' || 'warp' => 'lenscorrection=k1=-0.18:k2=-0.04',
    'vivid' || 'pop' => 'eq=saturation=1.35:contrast=1.1',
    'sepia' || 'vhs' || 'vintage' =>
      'colorchannelmixer=.393:.769:.189:0:.349:.686:.168:0:.272:.534:.131',
    'cinema' => 'eq=contrast=1.12:saturation=0.92:brightness=-0.04',
    _ => null,
  };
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
String buildFfmpegScalePadBlurFilter({
  required int width,
  required int height,
  required PreviewLook look,
}) {
  var filter = 'scale=$width:$height:force_original_aspect_ratio=decrease,'
      'pad=$width:$height:(ow-iw)/2:(oh-ih)/2:black';
  final fx = ffmpegVisualEffectFilterSuffix(look);
  if (fx != null) {
    filter = '$filter,$fx';
  }
  return filter;
}
