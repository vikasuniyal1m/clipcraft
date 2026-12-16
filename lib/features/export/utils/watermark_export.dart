// FFmpeg drawtext fragment for an export corner watermark.

/// Escapes [text] for FFmpeg `drawtext=text=...`.
String escapeDrawtext(String text) {
  return text
      .replaceAll(r'\', r'\\')
      .replaceAll(':', r'\:')
      .replaceAll("'", r"\'")
      .replaceAll('%', r'\%');
}

/// Builds a bottom-right semi-transparent watermark filter, or null when off.
String? ffmpegWatermarkFilter({
  required bool enabled,
  required String text,
  String? fontFile,
}) {
  if (!enabled) return null;
  final label = text.trim().isEmpty ? 'ClipCraft' : text.trim();
  final escaped = escapeDrawtext(label);
  final fontParam =
      fontFile != null && fontFile.isNotEmpty ? ":fontfile='$fontFile'" : '';
  return "drawtext=text='$escaped'$fontParam:fontsize=22:"
      'fontcolor=white@0.42:borderw=1:bordercolor=black@0.25:'
      'x=w-tw-28:y=h-th-24';
}

/// Appends [ffmpegWatermarkFilter] onto an existing `-vf` chain.
String appendWatermarkFilter(
  String videoFilter, {
  required bool enabled,
  required String text,
  String? fontFile,
}) {
  final fx = ffmpegWatermarkFilter(
    enabled: enabled,
    text: text,
    fontFile: fontFile,
  );
  if (fx == null) return videoFilter;
  if (videoFilter.isEmpty) return fx;
  return '$videoFilter,$fx';
}
