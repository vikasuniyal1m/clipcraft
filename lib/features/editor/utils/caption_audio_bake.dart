// FFmpeg bake: video clip audio → 16 kHz mono WAV for speech recognition.

import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../projects/models/audio_track.dart';
import '../../projects/models/video_clip.dart';

/// Speech models expect 16 kHz mono PCM; anything richer is wasted upload.
const int _kSttSampleRate = 16000;

/// Extracts the trimmed, speed-adjusted audio of [clip] as a mono WAV file.
///
/// Returns the output path, or `null` when the clip has no usable audio or
/// FFmpeg fails. Callers should treat `null` as "skip this clip".
Future<String?> bakeClipAudioForStt({
  required String projectId,
  required VideoClip clip,
}) async {
  final source = File(clip.playbackSourcePath);
  if (!source.existsSync()) return null;

  // Speed is applied later when cues are mapped onto the timeline, so bake the
  // untouched source span here.
  final durationMs = clip.playsReversedBake
      ? clip.visibleDurationMs
      : clip.trimmedSourceDurationMs;
  if (durationMs < 400) return null;

  try {
    final dir = await _sttDir(projectId);
    final outputPath = p.join(dir.path, '${clip.id}.wav');
    final existing = File(outputPath);
    if (existing.existsSync()) {
      await existing.delete();
    }

    // A reversed bake is already trimmed, so only seek on the raw source.
    final trimmed = !clip.playsReversedBake;
    final command = [
      '-y',
      if (trimmed) ...['-ss', (clip.trimStartMs / 1000).toStringAsFixed(3)],
      if (trimmed) ...['-t', (durationMs / 1000).toStringAsFixed(3)],
      '-i',
      _quote(clip.playbackSourcePath),
      '-vn',
      '-ac',
      '1',
      '-ar',
      '$_kSttSampleRate',
      '-c:a',
      'pcm_s16le',
      _quote(outputPath),
    ].join(' ');

    final ok = await _runFfmpeg(command);
    if (!ok) return null;

    final out = File(outputPath);
    // A header-only WAV means the clip had no audio stream.
    if (!out.existsSync() || out.lengthSync() < 2048) return null;
    return outputPath;
  } catch (_) {
    return null;
  }
}

/// Extracts the trimmed audio of [track] as a mono WAV file for transcription.
///
/// Returns the output path, or `null` when the track is too short to caption
/// or FFmpeg fails.
Future<String?> bakeAudioTrackForStt({
  required String projectId,
  required AudioTrack track,
}) async {
  final source = File(track.sourcePath);
  if (!source.existsSync()) return null;

  final durationMs = track.effectiveTrimEndMs - track.trimStartMs;
  if (durationMs < 400) return null;

  try {
    final dir = await _sttDir(projectId);
    final outputPath = p.join(dir.path, 'track_${track.id}.wav');
    final existing = File(outputPath);
    if (existing.existsSync()) {
      await existing.delete();
    }

    final command = [
      '-y',
      '-ss',
      (track.trimStartMs / 1000).toStringAsFixed(3),
      '-t',
      (durationMs / 1000).toStringAsFixed(3),
      '-i',
      _quote(track.sourcePath),
      '-vn',
      '-ac',
      '1',
      '-ar',
      '$_kSttSampleRate',
      '-c:a',
      'pcm_s16le',
      _quote(outputPath),
    ].join(' ');

    if (!await _runFfmpeg(command)) return null;

    final out = File(outputPath);
    if (!out.existsSync() || out.lengthSync() < 2048) return null;
    return outputPath;
  } catch (_) {
    return null;
  }
}

/// Deletes the temporary STT bakes for [projectId].
Future<void> clearSttCache(String projectId) async {
  try {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'editor_media', projectId, 'stt'));
    if (dir.existsSync()) {
      await dir.delete(recursive: true);
    }
  } catch (_) {
    // Cache cleanup is best-effort.
  }
}

Future<Directory> _sttDir(String projectId) async {
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(docs.path, 'editor_media', projectId, 'stt'));
  if (!dir.existsSync()) {
    await dir.create(recursive: true);
  }
  return dir;
}

Future<bool> _runFfmpeg(String command) async {
  final completer = Completer<bool>();
  await FFmpegKit.executeAsync(command, (session) async {
    final code = await session.getReturnCode();
    if (!completer.isCompleted) {
      completer.complete(ReturnCode.isSuccess(code));
    }
  });
  return completer.future.timeout(
    const Duration(seconds: 120),
    onTimeout: () => false,
  );
}

String _quote(String path) {
  if (Platform.isWindows) {
    return '"${path.replaceAll('"', r'\"')}"';
  }
  return "'${path.replaceAll("'", r"'\''")}'";
}
