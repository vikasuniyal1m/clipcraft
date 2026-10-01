// Maps [ChromaKeyState] onto FFmpeg colour-key filter fragments.

import '../../projects/models/chroma_key_state.dart';

/// Keys out [state] and leaves the result with a live alpha channel.
///
/// Meant for sources that are composited over something else — a PIP overlay
/// or a sticker — where the holes should stay transparent.
///
/// Returns `null` when the key is off, so callers can skip the filter entirely.
String? buildChromaKeyAlphaFilter(ChromaKeyState? state) {
  if (state == null || !state.isActive) return null;
  final color = ffmpegHexColor(state.keyColor);
  final similarity = state.safeSimilarity.toStringAsFixed(3);
  final blend = state.safeBlend.toStringAsFixed(3);
  return 'format=rgba,colorkey=$color:$similarity:$blend';
}

/// Keys out [state] and flattens the holes onto [ChromaKeyState.fillColor].
///
/// A main video clip has nothing behind it, so its alpha would be crushed to
/// black by the h264 `yuv420p` conversion. Instead the chain splits the frame,
/// paints one branch as a solid fill with `drawbox` and overlays the keyed
/// frame on top. `drawbox` is used rather than a `color` source because a `-vf`
/// graph must have exactly one input.
///
/// Returns `null` when the key is off.
String? buildChromaKeyFlattenFilter(ChromaKeyState? state) {
  if (state == null || !state.isActive) return null;
  final keyed = buildChromaKeyAlphaFilter(state);
  if (keyed == null) return null;
  final fill = ffmpegHexColor(state.fillColor);
  return 'split[ckbg][ckfg];'
      '[ckbg]drawbox=x=0:y=0:w=iw:h=ih:color=$fill:t=fill[ckbase];'
      '[ckfg]$keyed[ckcut];'
      '[ckbase][ckcut]overlay=0:0:format=auto,format=yuv420p';
}

/// Inserts a flattening chroma key in front of a clip's scale/pad chain.
///
/// Callers prepend the crop chain afterwards, which puts the key after crop /
/// rotate / flip — so the user keys exactly what the preview frames — and
/// before scale, pad and the colour grade, so grading cannot drift the key
/// colour out of range before it is matched.
String prependClipChromaKeyFilter(String videoFilter, ChromaKeyState? state) {
  final fragment = buildChromaKeyFlattenFilter(state);
  if (fragment == null) return videoFilter;
  if (videoFilter.isEmpty) return fragment;
  return '$fragment,$videoFilter';
}
