// Pre-bakes [AudioTrack] FX into a temp file for PVE export.

import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;

import '../../projects/models/audio_track.dart';
import '../../projects/models/video_clip.dart';
import '../../editor/utils/speed_curve.dart';
import 'audio_fx.dart';
import 'clip_speed_export.dart';

/// True when [track] needs an FFmpeg bake before PVE.
bool audioTrackNeedsPveBake(
  AudioTrack track, {
  List<({int startMs, int endMs})> duckWindows = const [],
  int videoEndMs = 0,
}) {
  if (track.muted || track.visibleDurationMs <= 0) return false;
  final speed = track.speed <= 0 ? 1.0 : track.speed;
  if ((speed - 1.0).abs() > 0.01) return true;
  if (track.fadeInMs > 0 || track.fadeOutMs > 0) return true;
  if (track.denoise || track.voiceEnhance) return true;
  if (track.pitchSemitones.abs() > 0.05) return true;
  if (track.bassBoost > 0.02) return true;
  if (track.midBoost > 0.02 || track.trebleBoost > 0.02) return true;
  if (track.loudnessNormalize) return true;
  if (track.voiceEffect != 'none') return true;
  if (trackShouldDuck(track, duckWindows, videoEndMs: videoEndMs)) return true;
  return false;
}

/// Builds the `-af` / filter_complex chain for one track cycle + optional loop.
///
/// Volume is left to PVE except auto-duck (relative dip baked in).
String? buildAudioTrackBakeFilter(
  AudioTrack track, {
  List<({int startMs, int endMs})> duckWindows = const [],
  int videoEndMs = 0,
}) {
  final speed = track.speed <= 0 ? 1.0 : track.speed.clamp(0.5, 2.0);
  final cycleMs = track.visibleDurationMs;
  if (cycleMs <= 0) return null;

  final parts = <String>[];
  if ((speed - 1.0).abs() > 0.01) {
    parts.add(buildAtempoChain(speed));
  }
  parts.addAll(audioFxFilterParts(track));

  final fadeInMs = track.fadeInMs.clamp(0, cycleMs);
  final fadeOutMs = track.fadeOutMs.clamp(0, cycleMs);
  if (fadeInMs > 0) {
    final d = (fadeInMs / 1000).toStringAsFixed(3);
    parts.add('afade=t=in:st=0:d=$d');
  }
  if (fadeOutMs > 0) {
    final d = (fadeOutMs / 1000).toStringAsFixed(3);
    final st = ((cycleMs - fadeOutMs) / 1000).toStringAsFixed(3);
    parts.add('afade=t=out:st=$st:d=$d');
  }

  if (track.loop && videoEndMs > 0) {
    final spanMs = audioTimelineSpanMs(track, videoEndMs: videoEndMs);
    if (spanMs > cycleMs + 40) {
      final cycleSamples = mathMax(1, (cycleMs * 44.1).round());
      final loops = (spanMs / cycleMs).ceil() - 1;
      if (loops > 0) {
        parts.add('aloop=loop=$loops:size=$cycleSamples');
        parts.add('atrim=0:${(spanMs / 1000).toStringAsFixed(3)}');
        parts.add('asetpts=PTS-STARTPTS');
      }
    }
  }

  final spanForDuck = audioTimelineSpanMs(track, videoEndMs: videoEndMs);
  final duck = duckVolumeFilter(
    track: track,
    voiceoverWindows: duckWindows,
    spanMs: spanForDuck,
  );
  if (duck != null) parts.add(duck);

  if (parts.isEmpty) return null;
  return parts.join(',');
}

int mathMax(int a, int b) => a > b ? a : b;

/// Trims + FX [track] into [outputPath] (AAC). Returns false on fail.
Future<bool> bakeAudioTrackForPve({
  required AudioTrack track,
  required String outputPath,
  List<({int startMs, int endMs})> duckWindows = const [],
  int videoEndMs = 0,
}) async {
  final input = track.sourcePath.trim();
  if (input.isEmpty || !File(input).existsSync()) return false;

  final startSec = (track.trimStartMs / 1000).toStringAsFixed(3);
  final sourceDurSec =
      (track.trimmedSourceDurationMs / 1000).toStringAsFixed(3);
  final af = buildAudioTrackBakeFilter(
    track,
    duckWindows: duckWindows,
    videoEndMs: videoEndMs,
  );

  final quotedIn = _quote(input);
  final quotedOut = _quote(outputPath);
  final spanMs = audioTimelineSpanMs(track, videoEndMs: videoEndMs);
  final outDur = (spanMs / 1000).toStringAsFixed(3);
  final command = [
    '-y',
    '-ss',
    startSec,
    '-t',
    sourceDurSec,
    '-i',
    quotedIn,
    if (af != null) ...['-af', af],
    '-t',
    outDur,
    '-vn',
    '-c:a',
    'aac',
    '-b:a',
    '192k',
    quotedOut,
  ].join(' ');

  final session = await FFmpegKit.execute(command);
  final code = await session.getReturnCode();
  if (!ReturnCode.isSuccess(code)) return false;
  return File(outputPath).existsSync();
}

/// Extracts + cleans original audio from a video clip for PVE.
Future<bool> bakeOriginalClipAudio({
  required VideoClip clip,
  required String outputPath,
  bool denoise = true,
  bool voiceEnhance = false,
}) async {
  final input = clip.sourcePath.trim();
  if (input.isEmpty || !File(input).existsSync()) return false;
  final startSec = (clip.trimStartMs / 1000).toStringAsFixed(3);
  final durSec = (clip.trimmedSourceDurationMs / 1000).toStringAsFixed(3);
  if (clip.trimmedSourceDurationMs <= 0) return false;

  final speed = videoClipAverageSpeed(clip);
  final fx = originalAudioFxFilter(
    denoise: denoise,
    voiceEnhance: voiceEnhance,
  );
  final parts = <String>[
    if (fx != null) fx,
    if (clip.reversed) 'areverse',
    if ((speed - 1.0).abs() > 0.01) buildAtempoChain(speed),
  ];
  if (parts.isEmpty) {
    parts.add('anull');
  }

  final command = [
    '-y',
    '-ss',
    startSec,
    '-t',
    durSec,
    '-i',
    _quote(input),
    '-vn',
    '-af',
    parts.join(','),
    '-c:a',
    'aac',
    '-b:a',
    '192k',
    _quote(outputPath),
  ].join(' ');

  final session = await FFmpegKit.execute(command);
  final code = await session.getReturnCode();
  if (!ReturnCode.isSuccess(code)) return false;
  return File(outputPath).existsSync();
}

/// Preview-only bake: denoise / enhance / pitch / bass (speed + fade stay live).
bool audioTrackNeedsPreviewFx(AudioTrack track) {
  if (track.muted || track.visibleDurationMs <= 0) return false;
  return track.denoise ||
      track.voiceEnhance ||
      track.pitchSemitones.abs() > 0.05 ||
      track.bassBoost > 0.02 ||
      track.midBoost > 0.02 ||
      track.trebleBoost > 0.02 ||
      track.loudnessNormalize;
}

/// Writes a denoised/pitched/bass-boosted copy for editor preview.
Future<String?> bakePreviewAudioFx({
  required AudioTrack track,
  required Directory workDir,
}) async {
  if (!audioTrackNeedsPreviewFx(track)) return track.sourcePath;
  final input = track.sourcePath.trim();
  if (input.isEmpty || !File(input).existsSync()) return null;

  final key =
      '${track.id}_${track.denoise}_${track.voiceEnhance}_'
      '${track.pitchSemitones.toStringAsFixed(2)}_'
      '${track.bassBoost.toStringAsFixed(2)}_'
      '${track.midBoost.toStringAsFixed(2)}_'
      '${track.trebleBoost.toStringAsFixed(2)}_'
      '${track.loudnessNormalize}_'
      '${track.trimStartMs}_${track.effectiveTrimEndMs}';
  final safe = key.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final outputPath = p.join(workDir.path, 'preview_fx_$safe.m4a');
  final existing = File(outputPath);
  if (existing.existsSync() && existing.lengthSync() > 64) {
    return outputPath;
  }

  final fx = audioFxFilterParts(track);
  if (fx.isEmpty) return track.sourcePath;
  final startSec = (track.trimStartMs / 1000).toStringAsFixed(3);
  final sourceDurSec =
      (track.trimmedSourceDurationMs / 1000).toStringAsFixed(3);
  final command = [
    '-y',
    '-ss',
    startSec,
    '-t',
    sourceDurSec,
    '-i',
    _quote(input),
    '-af',
    fx.join(','),
    '-vn',
    '-c:a',
    'aac',
    '-b:a',
    '160k',
    _quote(outputPath),
  ].join(' ');
  final session = await FFmpegKit.execute(command);
  final code = await session.getReturnCode();
  if (!ReturnCode.isSuccess(code) || !File(outputPath).existsSync()) {
    return track.sourcePath;
  }
  return outputPath;
}

/// Writes a unique bake path under [workDir] for [track].
String audioBakeOutputPath(Directory workDir, AudioTrack track) {
  final safeId = track.id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  return p.join(workDir.path, 'audio_bake_$safeId.m4a');
}

/// Bake path for denoised original audio of [clipId].
String originalDenoiseBakePath(Directory workDir, String clipId) {
  final safeId = clipId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  return p.join(workDir.path, 'original_denoise_$safeId.m4a');
}

String _quote(String path) {
  if (Platform.isWindows) {
    return '"${path.replaceAll('"', r'\"')}"';
  }
  return "'${path.replaceAll("'", r"'\''")}'";
}
