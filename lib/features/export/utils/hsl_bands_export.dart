// Bakes [HslBandsState] into a temporary `.cube` LUT for FFmpeg `lut3d`.

import 'dart:io';

import 'package:path/path.dart' as p;

import '../../projects/models/hsl_bands.dart';
import 'ffmpeg_color_matrix_export.dart';

/// Writes a `.cube` for [bands] under [workDir], or null when identity.
Future<String?> writeHslBandsCubeFile({
  required HslBandsState bands,
  required Directory workDir,
  required String clipId,
}) async {
  if (bands.isIdentity) return null;
  final safe = clipId.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final path = p.join(workDir.path, 'hsl_bands_$safe.cube');
  final file = File(path);
  await file.writeAsString(generateHslBandsCubeText(bands), flush: true);
  return path;
}

/// Appends HSL-band `lut3d` when a cube was written for this clip.
String appendHslBandsLut3dFilter(String videoFilter, String? cubePath) {
  return appendFfmpegLut3dFilter(videoFilter, cubePath);
}
