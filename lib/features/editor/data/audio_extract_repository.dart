// FFmpeg extract: video clip audio → sandbox AAC track.

import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:ffmpeg_kit_flutter_new/statistics.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/api/api_result.dart';
import '../../projects/models/audio_track.dart';
import '../../projects/models/video_clip.dart';
import '../utils/timeline_layout.dart';
import 'i_audio_extract_repository.dart';

/// FFmpeg-backed [IAudioExtractRepository].
class AudioExtractRepository implements IAudioExtractRepository {
  /// Creates an [AudioExtractRepository].
  const AudioExtractRepository();

  @override
  Future<Result<AudioTrack>> extractFromClip({
    required String projectId,
    required VideoClip clip,
    void Function(double progress)? onProgress,
  }) async {
    final source = File(clip.sourcePath);
    if (!source.existsSync()) {
      return const Failure(
        message: 'Video file is missing.',
        code: 'MISSING_VIDEO',
      );
    }

    final durationMs = clip.visibleDurationMs;
    if (durationMs < 200) {
      return const Failure(
        message: 'This clip is too short to extract audio.',
        code: 'CLIP_TOO_SHORT',
      );
    }

    try {
      final docs = await getApplicationDocumentsDirectory();
      final dir =
          Directory(p.join(docs.path, 'editor_media', projectId, 'audio'));
      if (!dir.existsSync()) {
        await dir.create(recursive: true);
      }

      final id = AudioTrack.newId();
      final outputPath = p.join(dir.path, '$id.m4a');
      onProgress?.call(0.05);

      final startSec = (clip.trimStartMs / 1000).toStringAsFixed(3);
      final durSec = (durationMs / 1000).toStringAsFixed(3);
      final command = [
        '-y',
        '-ss',
        startSec,
        '-t',
        durSec,
        '-i',
        _quote(clip.sourcePath),
        '-vn',
        '-acodec',
        'aac',
        '-b:a',
        '192k',
        _quote(outputPath),
      ].join(' ');

      final ffmpegResult = await _runFfmpeg(
        command: command,
        expectedDurationMs: durationMs,
        onProgress: onProgress,
      );
      switch (ffmpegResult) {
        case Failure(:final message, :final code):
          return Failure(message: message, code: code);
        case Success():
          break;
      }

      final out = File(outputPath);
      if (!out.existsSync() || out.lengthSync() < 64) {
        return const Failure(
          message: 'This video has no audio to extract.',
          code: 'NO_AUDIO_STREAM',
        );
      }

      var probed = await _probeDurationMs(outputPath);
      if (probed <= 0) probed = durationMs;

      onProgress?.call(1);

      final name = clip.originalFileName?.trim();
      return Success(
        AudioTrack(
          id: id,
          sourcePath: outputPath,
          sourceDurationMs: probed,
          trimEndMs: probed,
          timelineStartMs: clampAudioTimelineStartMs(clip.timelineStartMs),
          originalFileName:
              (name != null && name.isNotEmpty) ? '$name audio' : 'Extracted audio',
        ),
      );
    } catch (_) {
      return const Failure(
        message: 'Could not extract audio. Please try again.',
        code: 'EXTRACT_FAILED',
      );
    }
  }

  Future<Result<void>> _runFfmpeg({
    required String command,
    required int expectedDurationMs,
    void Function(double progress)? onProgress,
  }) async {
    final completer = Completer<Result<void>>();
    await FFmpegKit.executeAsync(
      command,
      (session) async {
        final returnCode = await session.getReturnCode();
        if (ReturnCode.isSuccess(returnCode)) {
          if (!completer.isCompleted) {
            completer.complete(const Success<void>(null));
          }
        } else if (!completer.isCompleted) {
          completer.complete(
            const Failure(
              message: 'Could not extract audio from this video.',
              code: 'FFMPEG_FAILED',
            ),
          );
        }
      },
      null,
      (Statistics statistics) {
        final time = statistics.getTime();
        if (time <= 0 || expectedDurationMs <= 0) return;
        onProgress?.call((time / expectedDurationMs).clamp(0.05, 0.95));
      },
    );
    return completer.future;
  }

  Future<int> _probeDurationMs(String path) async {
    final player = AudioPlayer();
    try {
      final duration = await player
          .setFilePath(path)
          .timeout(const Duration(seconds: 8));
      return duration?.inMilliseconds ?? 0;
    } catch (_) {
      return 0;
    } finally {
      await player.dispose();
    }
  }

  String _quote(String path) {
    if (Platform.isWindows) {
      return '"${path.replaceAll('"', r'\"')}"';
    }
    return "'${path.replaceAll("'", r"'\''")}'";
  }
}
