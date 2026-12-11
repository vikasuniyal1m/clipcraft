// Builds SubRip (.srt) text from Auto Caption layers.

import 'dart:io';

import 'package:path/path.dart' as p;

import '../../projects/models/text_layer.dart';

/// Formats [totalMs] as `HH:MM:SS,mmm` for SRT timestamps.
String formatSrtTimestamp(int totalMs) {
  final ms = totalMs < 0 ? 0 : totalMs;
  final hours = ms ~/ 3600000;
  final minutes = (ms % 3600000) ~/ 60000;
  final seconds = (ms % 60000) ~/ 1000;
  final millis = ms % 1000;
  String two(int n) => n.toString().padLeft(2, '0');
  String three(int n) => n.toString().padLeft(3, '0');
  return '${two(hours)}:${two(minutes)}:${two(seconds)},${three(millis)}';
}

/// Builds SRT body from caption [TextLayer]s (ignores hand-typed text).
String buildSrtFromCaptionLayers(List<TextLayer> layers) {
  final captions = [
    for (final layer in layers)
      if (layer.isCaption && layer.text.trim().isNotEmpty) layer,
  ]..sort((a, b) => a.timelineStartMs.compareTo(b.timelineStartMs));

  final buffer = StringBuffer();
  for (var i = 0; i < captions.length; i++) {
    final layer = captions[i];
    final start = layer.timelineStartMs + layer.trimStartMs;
    final end = layer.timelineStartMs + layer.effectiveTrimEndMs;
    if (end <= start) continue;
    if (buffer.isNotEmpty) buffer.writeln();
    buffer
      ..writeln('${i + 1}')
      ..writeln(
        '${formatSrtTimestamp(start)} --> ${formatSrtTimestamp(end)}',
      )
      ..writeln(layer.text.trim());
  }
  return buffer.toString();
}

/// Writes `[videoPath].srt` next to the MP4 when captions exist.
///
/// Returns the srt path, or `null` when there was nothing to write.
Future<String?> writeSidecarSrt({
  required String videoPath,
  required List<TextLayer> textLayers,
}) async {
  final body = buildSrtFromCaptionLayers(textLayers);
  if (body.trim().isEmpty) return null;
  final srtPath = p.setExtension(videoPath, '.srt');
  await File(srtPath).writeAsString(body, flush: true);
  return srtPath;
}
