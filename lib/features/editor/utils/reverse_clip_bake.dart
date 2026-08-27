// Bakes a trimmed clip segment into a reversed MP4 for smooth preview.

import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../projects/models/video_clip.dart';

/// Cache directory for reversed preview media.
Future<Directory> reverseCacheDirectory(String projectId) async {
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(docs.path, 'editor_reverse', projectId));
  if (!dir.existsSync()) {
    await dir.create(recursive: true);
  }
  return dir;
}

/// Deterministic cache path for [clip]'s current trim window.
Future<String> reverseCachePathForClip({
  required String projectId,
  required VideoClip clip,
}) async {
  final dir = await reverseCacheDirectory(projectId);
  final name =
      'rev_${clip.id}_${clip.trimStartMs}_${clip.effectiveTrimEndMs}.mp4';
  return p.join(dir.path, name);
}

String _quote(String path) {
  if (Platform.isWindows) {
    return '"${path.replaceAll('"', r'\"')}"';
  }
  return "'${path.replaceAll("'", r"'\''")}'";
}

String _seconds(int ms) => (ms / 1000).toStringAsFixed(3);

bool _isValidBake(File file) {
  try {
    return file.existsSync() && file.lengthSync() > 1024;
  } catch (_) {
    return false;
  }
}

Future<bool> _runFfmpeg(String command) async {
  try {
    final session = await FFmpegKit.execute(command).timeout(
      const Duration(seconds: 90),
    );
    final code = await session.getReturnCode();
    return ReturnCode.isSuccess(code);
  } on TimeoutException {
    try {
      await FFmpegKit.cancel();
    } catch (_) {}
    return false;
  } catch (_) {
    return false;
  }
}

/// Preview-oriented reverse bake (video-only, fast preset).
///
/// Audio is omitted so short split pieces reverse quickly and play smoothly;
/// export still applies full reverse with audio.
Future<String?> bakeReversedClipPreview({
  required String projectId,
  required VideoClip clip,
}) async {
  final input = clip.sourcePath.trim();
  if (input.isEmpty || !File(input).existsSync()) return null;
  final spanMs = clip.trimmedSourceDurationMs;
  if (spanMs < 80) return null;

  final outPath = await reverseCachePathForClip(
    projectId: projectId,
    clip: clip,
  );
  final existing = File(outPath);
  if (_isValidBake(existing)) {
    return outPath;
  }

  final start = _seconds(clip.trimStartMs);
  final dur = _seconds(spanMs);
  final quotedIn = _quote(input);
  final quotedOut = _quote(outPath);

  // Accurate cut then reverse. Preview is video-only + ultrafast for smooth UX
  // after split (short segments must reverse without hitching the editor).
  final previewCmd = [
    '-y',
    '-ss',
    start,
    '-t',
    dur,
    '-i',
    quotedIn,
    '-an',
    '-vf',
    'reverse,format=yuv420p',
    '-c:v',
    'libx264',
    '-preset',
    'ultrafast',
    '-crf',
    '23',
    '-pix_fmt',
    'yuv420p',
    '-movflags',
    '+faststart',
    '-fflags',
    '+genpts',
    quotedOut,
  ].join(' ');

  if (await _runFfmpeg(previewCmd) && _isValidBake(existing)) {
    return outPath;
  }

  try {
    if (existing.existsSync()) await existing.delete();
  } catch (_) {}

  // Fallback: filter-based trim (more accurate on some Windows builds).
  final startSec = clip.trimStartMs / 1000.0;
  final endSec = clip.effectiveTrimEndMs / 1000.0;
  final filterTrim = [
    '-y',
    '-i',
    quotedIn,
    '-an',
    '-vf',
    'trim=start=$startSec:end=$endSec,setpts=PTS-STARTPTS,reverse,format=yuv420p',
    '-c:v',
    'libx264',
    '-preset',
    'ultrafast',
    '-crf',
    '23',
    '-pix_fmt',
    'yuv420p',
    '-movflags',
    '+faststart',
    quotedOut,
  ].join(' ');

  if (await _runFfmpeg(filterTrim) && _isValidBake(existing)) {
    return outPath;
  }

  try {
    if (existing.existsSync()) await existing.delete();
  } catch (_) {}
  return null;
}

/// Appends FFmpeg reverse filters for export (after other `-vf` pieces).
String appendVideoReverseFilter(String filter, {required bool reversed}) {
  if (!reversed) return filter;
  if (filter.isEmpty) return 'reverse';
  return '$filter,reverse';
}

/// Audio reverse stage for export when [reversed] is true.
String? buildClipReverseAudioFilter({required bool reversed}) {
  if (!reversed) return null;
  return 'areverse';
}
