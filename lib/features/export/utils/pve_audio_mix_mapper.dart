// Maps timeline [AudioTrack]s + original volume → PVE audio fields.

import 'dart:io';

import 'package:pro_video_editor/pro_video_editor.dart' as pve;

import '../../projects/models/audio_track.dart';
import '../../projects/models/editor_project.dart';
import 'audio_fx.dart';
import 'audio_track_bake.dart';

/// True when original audio needs an FFmpeg bake (denoise or Voice Enhance).
bool projectNeedsOriginalAudioBake(EditorProject project) {
  return (project.originalAudioDenoise || project.originalAudioVoiceEnhance) &&
      project.originalPlaybackVolume > 0.001;
}

/// Whether original clip audio should be kept in the export.
///
/// When [replaceOriginal] is true (PVE bake dir available + FX on),
/// original is muted and replaced by baked cleaned tracks.
bool pveEnableOriginalAudio(
  EditorProject project, {
  bool replaceOriginal = false,
}) {
  if (replaceOriginal && projectNeedsOriginalAudioBake(project)) {
    return false;
  }
  return project.originalPlaybackVolume > 0.001;
}

/// Volume applied to every video segment's original audio (0 = mute).
double? pveOriginalSegmentVolume(
  EditorProject project, {
  bool replaceOriginal = false,
}) {
  if (replaceOriginal && projectNeedsOriginalAudioBake(project)) {
    return 0.0;
  }
  final vol = project.originalPlaybackVolume.clamp(0.0, 1.0);
  if ((vol - 1.0).abs() < 0.001) return null;
  return vol;
}

/// Maps project music / SFX / VO clips to PVE [VideoAudioTrack]s.
Future<List<pve.VideoAudioTrack>> mapProjectAudioTracks(
  EditorProject project, {
  Directory? workDir,
}) async {
  final videoEnd = videoTimelineEndMs(project.videoClips);
  final duckWindows = project.autoDuckMusic
      ? voiceoverDuckWindows(project.audioTracks)
      : const <({int startMs, int endMs})>[];

  final result = <pve.VideoAudioTrack>[];
  if (workDir != null && projectNeedsOriginalAudioBake(project)) {
    result.addAll(
      await mapOriginalDenoiseAudioTracks(
        project: project,
        workDir: workDir,
      ),
    );
  }

  for (final track in project.audioTracks) {
    final mapped = await mapAudioTrackToVideoAudioTrack(
      track,
      workDir: workDir,
      videoEndMs: videoEnd,
      duckWindows: duckWindows,
    );
    if (mapped != null) result.add(mapped);
  }
  return result;
}

/// Cleaned original-video audio as custom PVE tracks (one per clip).
Future<List<pve.VideoAudioTrack>> mapOriginalDenoiseAudioTracks({
  required EditorProject project,
  required Directory workDir,
}) async {
  final volume = project.originalPlaybackVolume.clamp(0.0, 1.0);
  final result = <pve.VideoAudioTrack>[];
  for (final clip in project.videoClips) {
    if (clip.trimmedSourceDurationMs <= 0) continue;
    final path = originalDenoiseBakePath(workDir, clip.id);
    final ok = await bakeOriginalClipAudio(
      clip: clip,
      outputPath: path,
      denoise: project.originalAudioDenoise,
      voiceEnhance: project.originalAudioVoiceEnhance,
    );
    if (!ok) continue;
    final start = clip.timelineStartMs < 0 ? 0 : clip.timelineStartMs;
    final end = start + clip.visibleDurationMs;
    if (end <= start) continue;
    result.add(
      pve.VideoAudioTrack(
        path: path,
        volume: volume,
        loop: false,
        startTime: Duration(milliseconds: start),
        endTime: Duration(milliseconds: end),
      ),
    );
  }
  return result;
}

/// Maps one [AudioTrack] to a PVE custom audio track, or null if skipped.
Future<pve.VideoAudioTrack?> mapAudioTrackToVideoAudioTrack(
  AudioTrack track, {
  Directory? workDir,
  int videoEndMs = 0,
  List<({int startMs, int endMs})> duckWindows = const [],
}) async {
  if (track.muted) return null;
  if (track.visibleDurationMs <= 0) return null;
  final path = track.sourcePath.trim();
  if (path.isEmpty) return null;
  if (!File(path).existsSync() &&
      !(path.contains('/') || path.contains(r'\'))) {
    return null;
  }

  final vol = track.volume.clamp(0.0, 1.0);
  if (vol <= 0.001) return null;

  final timelineStart = track.timelineStartMs < 0 ? 0 : track.timelineStartMs;
  final spanMs = audioTimelineSpanMs(track, videoEndMs: videoEndMs);
  final timelineEnd = timelineStart + spanMs;
  if (timelineEnd <= timelineStart) return null;

  final needsBake = workDir != null &&
      audioTrackNeedsPveBake(
        track,
        duckWindows: duckWindows,
        videoEndMs: videoEndMs,
      );
  if (needsBake) {
    final bakedPath = audioBakeOutputPath(workDir, track);
    final ok = await bakeAudioTrackForPve(
      track: track,
      outputPath: bakedPath,
      duckWindows: duckWindows,
      videoEndMs: videoEndMs,
    );
    if (!ok) {
      return _directMappedTrack(
        track: track,
        path: path,
        volume: vol,
        timelineStart: timelineStart,
        timelineEnd: timelineEnd,
      );
    }
    return pve.VideoAudioTrack(
      path: bakedPath,
      volume: vol,
      loop: false,
      startTime: Duration(milliseconds: timelineStart),
      endTime: Duration(milliseconds: timelineEnd),
    );
  }

  return _directMappedTrack(
    track: track,
    path: path,
    volume: vol,
    timelineStart: timelineStart,
    timelineEnd: timelineEnd,
  );
}

pve.VideoAudioTrack _directMappedTrack({
  required AudioTrack track,
  required String path,
  required double volume,
  required int timelineStart,
  required int timelineEnd,
}) {
  return pve.VideoAudioTrack(
    path: path,
    volume: volume,
    loop: track.loop,
    audioStartTime: Duration(milliseconds: track.trimStartMs),
    audioEndTime: Duration(milliseconds: track.effectiveTrimEndMs),
    startTime: Duration(milliseconds: timelineStart),
    endTime: Duration(milliseconds: timelineEnd),
  );
}
