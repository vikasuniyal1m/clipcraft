// Capture a cover JPEG from the timeline playhead.

import 'dart:io';
import 'dart:math' as math;

import 'package:get_thumbnail_video/index.dart';
import 'package:get_thumbnail_video/video_thumbnail.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../projects/models/editor_project.dart';
import '../../projects/models/video_clip.dart';
import 'timeline_layout.dart';

/// Resolves the video clip + source time under [timelineMs].
({VideoClip clip, int sourceMs})? coverSourceAtPlayhead({
  required EditorProject project,
  required int timelineMs,
}) {
  final main = project.videoClips.where((c) => c.lane == 0).toList();
  final clips = main.isNotEmpty ? main : project.videoClips;
  if (clips.isEmpty) return null;
  final hit = clipSourceAtTimelineMs(clips, timelineMs);
  if (hit.clipIndex < 0 || hit.clipIndex >= clips.length) return null;
  return (clip: clips[hit.clipIndex], sourceMs: hit.sourceMs);
}

/// Candidate cover frames (playhead + evenly spaced timeline samples).
Future<List<({int timelineMs, String path})>> captureCoverThumbnailVariants({
  required EditorProject project,
  required int playheadTimelineMs,
  int count = 4,
  int maxWidth = 720,
  int quality = 80,
}) async {
  final end = project.timelineDurationMs;
  if (end <= 0 || project.videoClips.isEmpty) return const [];
  final samples = <int>{
    playheadTimelineMs.clamp(0, end),
    0,
    (end * 0.25).round(),
    (end * 0.5).round(),
    (end * 0.75).round(),
    math.max(0, end - 250),
  }.toList()
    ..sort();
  final out = <({int timelineMs, String path})>[];
  for (final ms in samples) {
    if (out.length >= count) break;
    final path = await captureCoverThumbnail(
      project: project,
      timelineMs: ms,
      maxWidth: maxWidth,
      quality: quality,
    );
    if (path == null) continue;
    out.add((timelineMs: ms, path: path));
  }
  return out;
}

/// Writes a JPEG cover frame for [project] at [timelineMs].
///
/// Returns the absolute file path, or null on failure.
Future<String?> captureCoverThumbnail({
  required EditorProject project,
  required int timelineMs,
  int maxWidth = 720,
  int quality = 85,
}) async {
  final hit = coverSourceAtPlayhead(project: project, timelineMs: timelineMs);
  if (hit == null) return null;
  final videoPath = hit.clip.playbackSourcePath.trim();
  if (videoPath.isEmpty || !File(videoPath).existsSync()) return null;

  try {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'editor_covers', project.id));
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final dest = p.join(dir.path, 'cover_$stamp.jpg');
    final file = await VideoThumbnail.thumbnailFile(
      video: videoPath,
      thumbnailPath: dir.path,
      imageFormat: ImageFormat.JPEG,
      maxWidth: maxWidth,
      quality: quality,
      timeMs: hit.sourceMs.clamp(0, 1 << 30),
    );
    final generated = File(file.path);
    if (!generated.existsSync() || generated.lengthSync() < 32) return null;
    if (generated.path != dest) {
      final renamed = await generated.rename(dest);
      return renamed.path;
    }
    return generated.path;
  } catch (_) {
    return null;
  }
}
