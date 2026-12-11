// Collage / freestyle still → short vertical Reel (Ken Burns-ish zoom).

import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path_provider/path_provider.dart';

import '../../photo/models/photo_export_options.dart';
import '../models/collage_project.dart';
import '../models/freestyle_project.dart';
import 'collage_exporter.dart';
import 'freestyle_exporter.dart';

/// Builds a ~[durationSec] MP4 from a flattened collage still.
Future<String> exportCollageAsReel(
  CollageProject project, {
  double durationSec = 3.5,
  PhotoExportOptions stillOptions = const PhotoExportOptions(
    format: PhotoExportFormat.jpg,
    jpgQuality: 92,
    preset: PhotoSocialPreset.igStory,
  ),
}) async {
  final stillPath = await exportCollageProject(project, options: stillOptions);
  return _stillToReel(stillPath, durationSec: durationSec);
}

/// Freestyle / AI Blend still → Reel.
Future<String> exportFreestyleAsReel(
  FreestyleProject project, {
  double durationSec = 3.5,
  PhotoExportOptions stillOptions = const PhotoExportOptions(
    format: PhotoExportFormat.jpg,
    jpgQuality: 92,
    preset: PhotoSocialPreset.igStory,
  ),
}) async {
  final stillPath =
      await exportFreestyleProject(project, options: stillOptions);
  return _stillToReel(stillPath, durationSec: durationSec);
}

Future<String> _stillToReel(
  String stillPath, {
  required double durationSec,
}) async {
  final dir = await getTemporaryDirectory();
  final outPath =
      '${dir.path}/clipkit_collage_reel_${DateTime.now().millisecondsSinceEpoch}.mp4';
  final frames = (durationSec * 30).round().clamp(45, 240);
  // Mild zoompan Ken Burns on a 9:16 canvas.
  final vf =
      "scale=1080:1920:force_original_aspect_ratio=decrease,"
      "pad=1080:1920:(ow-iw)/2:(oh-ih)/2,"
      "zoompan=z='min(zoom+0.0012,1.12)':d=$frames:s=1080x1920:fps=30";
  final cmd =
      '-y -loop 1 -i "$stillPath" -vf "$vf" -t $durationSec '
      '-c:v libx264 -pix_fmt yuv420p -movflags +faststart "$outPath"';
  final session = await FFmpegKit.execute(cmd);
  final code = await session.getReturnCode();
  if (!ReturnCode.isSuccess(code) || !File(outPath).existsSync()) {
    final fail = await session.getFailStackTrace();
    throw StateError('Collage Reel export failed: ${fail ?? code}');
  }
  return outPath;
}
