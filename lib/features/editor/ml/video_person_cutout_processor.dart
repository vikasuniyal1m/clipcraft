// Bakes ML Kit selfie segmentation across a clip trim window into a new
// MP4 (person on chroma-green). Preview/export play the bake + colorkey.

import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../photo/ml/selfie_cutout_processor.dart';
import '../../projects/models/chroma_key_state.dart';

class PersonCutoutBakeException implements Exception {
  PersonCutoutBakeException([this.message = 'Could not bake person cutout.']);

  final String message;

  @override
  String toString() => message;
}

/// Result of a person-background bake for one clip trim span.
class PersonCutoutBakeResult {
  const PersonCutoutBakeResult({
    required this.cachePath,
    required this.chromaKey,
  });

  final String cachePath;

  /// Green-screen key matched to [SelfieCutoutMode.greenScreen] fill.
  final ChromaKeyState chromaKey;
}

class VideoPersonCutoutProcessor {
  VideoPersonCutoutProcessor._();

  /// Extracts frames from [trimStartMs]…[trimEndMs], runs selfie cutout on
  /// each, and remuxes into an MP4 covering that span (0…duration).
  static Future<PersonCutoutBakeResult> bake({
    required String sourcePath,
    required int trimStartMs,
    required int trimEndMs,
    void Function(double progress)? onProgress,
  }) async {
    final spanMs = (trimEndMs - trimStartMs).clamp(200, 1 << 30);
    // Denser bake (~8fps short clips) — heat/time OK for smoother cutout.
    final fps = spanMs > 25000
        ? 4.0
        : spanMs > 12000
            ? 6.0
            : 8.0;
    final estimated = (spanMs / 1000.0 * fps).ceil().clamp(6, 160);
    final useFps = estimated >= 160
        ? (160 * 1000.0 / spanMs).clamp(2.0, fps)
        : fps;

    final work = await Directory(
      '${(await getTemporaryDirectory()).path}/clipkit_pcut_'
      '${DateTime.now().microsecondsSinceEpoch}',
    ).create(recursive: true);

    try {
      onProgress?.call(0.05);
      final extractPattern = p.join(work.path, 'raw_%04d.jpg');
      final extractCmd =
          '-y -ss ${(trimStartMs / 1000).toStringAsFixed(3)} '
          '-i "$sourcePath" '
          '-t ${(spanMs / 1000).toStringAsFixed(3)} '
          '-vf "fps=$useFps,scale=480:-2" '
          '-q:v 5 "$extractPattern"';
      final extractSession = await FFmpegKit.execute(extractCmd);
      final extractCode = await extractSession.getReturnCode();
      if (!ReturnCode.isSuccess(extractCode)) {
        throw PersonCutoutBakeException('Could not extract frames.');
      }

      final rawFrames = work
          .listSync()
          .whereType<File>()
          .where((f) => f.path.contains('raw_') && f.path.endsWith('.jpg'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
      if (rawFrames.isEmpty) {
        throw PersonCutoutBakeException('No frames found in this clip.');
      }

      onProgress?.call(0.12);
      var okFrames = 0;
      for (var i = 0; i < rawFrames.length; i++) {
        final raw = rawFrames[i];
        final outName = 'cut_${(i + 1).toString().padLeft(4, '0')}.png';
        final outPath = p.join(work.path, outName);
        try {
          final cut = await SelfieCutoutProcessor.process(
            sourcePath: raw.path,
            mode: SelfieCutoutMode.greenScreen,
          );
          await File(cut).copy(outPath);
          try {
            await File(cut).delete();
          } catch (_) {}
          okFrames++;
        } catch (_) {
          // Keep timeline continuous: copy raw as JPG→PNG via ffmpeg if cut fails.
          final fallback = await FFmpegKit.execute(
            '-y -i "${raw.path}" "$outPath"',
          );
          final code = await fallback.getReturnCode();
          if (ReturnCode.isSuccess(code) && File(outPath).existsSync()) {
            okFrames++;
          }
        }
        onProgress?.call(0.12 + 0.7 * ((i + 1) / rawFrames.length));
      }
      if (okFrames < 2) {
        throw PersonCutoutBakeException('Person not detected in this clip.');
      }

      final outPath =
          '${(await getTemporaryDirectory()).path}/clipkit_personcut_'
          '${DateTime.now().millisecondsSinceEpoch}.mp4';
      final cutPattern = p.join(work.path, 'cut_%04d.png');
      // Prefer audio from the trimmed source window when present.
      final muxCmd =
          '-y -framerate $useFps -i "$cutPattern" '
          '-ss ${(trimStartMs / 1000).toStringAsFixed(3)} '
          '-t ${(spanMs / 1000).toStringAsFixed(3)} '
          '-i "$sourcePath" '
          '-map 0:v:0 -map 1:a? '
          '-c:v libx264 -preset veryfast -pix_fmt yuv420p '
          '-c:a aac -shortest "$outPath"';
      final muxSession = await FFmpegKit.execute(muxCmd);
      final muxCode = await muxSession.getReturnCode();
      if (!ReturnCode.isSuccess(muxCode) || !File(outPath).existsSync()) {
        // Silent fallback without audio.
        final silent = await FFmpegKit.execute(
          '-y -framerate $useFps -i "$cutPattern" '
          '-c:v libx264 -preset veryfast -pix_fmt yuv420p '
          '-t ${(spanMs / 1000).toStringAsFixed(3)} "$outPath"',
        );
        final silentCode = await silent.getReturnCode();
        if (!ReturnCode.isSuccess(silentCode) || !File(outPath).existsSync()) {
          throw PersonCutoutBakeException('Could not encode cutout video.');
        }
      }

      onProgress?.call(1);
      return PersonCutoutBakeResult(
        cachePath: outPath,
        chromaKey: const ChromaKeyState(
          enabled: true,
          keyColor: kGreenScreenColor,
          similarity: 0.32,
          blend: 0.16,
          fill: ChromaFill.color,
          fillColor: 0xFF101010,
        ),
      );
    } finally {
      try {
        await work.delete(recursive: true);
      } catch (_) {}
    }
  }
}
