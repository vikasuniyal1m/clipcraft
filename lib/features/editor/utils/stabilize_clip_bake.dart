// Bakes a stabilized copy of a clip for preview + export (InShot-style).
// Tries two-pass `vidstab` first, then falls back to single-pass `deshake`.

import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;

import '../../../core/services/cache_cleanup_service.dart';
import '../../projects/models/video_clip.dart';

/// InShot-style stabilizer strength.
enum StabilizeLevel {
  /// Off / Original.
  original,
  low,
  standard,
  mostStable,
}

extension StabilizeLevelX on StabilizeLevel {
  String get label => switch (this) {
        StabilizeLevel.original => 'Original',
        StabilizeLevel.low => 'Low',
        StabilizeLevel.standard => 'Standard',
        StabilizeLevel.mostStable => 'Most Stable',
      };

  bool get isOn => this != StabilizeLevel.original;

  /// vidstabdetect shakiness (1–10).
  int get shakiness => switch (this) {
        StabilizeLevel.original => 0,
        StabilizeLevel.low => 3,
        StabilizeLevel.standard => 5,
        StabilizeLevel.mostStable => 8,
      };

  int get smoothing => switch (this) {
        StabilizeLevel.original => 0,
        StabilizeLevel.low => 5,
        StabilizeLevel.standard => 10,
        StabilizeLevel.mostStable => 20,
      };

  int get deshakeRadius => switch (this) {
        StabilizeLevel.original => 0,
        StabilizeLevel.low => 32,
        StabilizeLevel.standard => 64,
        StabilizeLevel.mostStable => 96,
      };

  static StabilizeLevel fromName(String? name) {
    for (final level in StabilizeLevel.values) {
      if (level.name == name) return level;
    }
    return StabilizeLevel.standard;
  }
}

/// Cache directory for stabilize preview/export media.
Future<Directory> stabilizeCacheDirectory(String projectId) =>
    editorProjectCacheDirectory('editor_stabilize', projectId);

/// Deterministic cache path for [clip]'s stabilize bake.
Future<String> stabilizeCachePathForClip({
  required String projectId,
  required VideoClip clip,
  StabilizeLevel level = StabilizeLevel.standard,
}) async {
  final dir = await stabilizeCacheDirectory(projectId);
  final name = 'stabilize_${clip.id}_${level.name}.mp4';
  return p.join(dir.path, name);
}

/// Live FFmpeg fragment when a bake is unavailable (export safety net).
String? ffmpegStabilizeFilter({
  required bool stabilize,
  StabilizeLevel level = StabilizeLevel.standard,
}) {
  if (!stabilize || level == StabilizeLevel.original) return null;
  final r = level.deshakeRadius;
  return 'deshake=rx=$r:ry=$r';
}

/// Appends [ffmpegStabilizeFilter] onto an existing `-vf` chain.
String appendVideoStabilizeFilter(
  String videoFilter, {
  required bool stabilize,
  StabilizeLevel level = StabilizeLevel.standard,
}) {
  final fx = ffmpegStabilizeFilter(stabilize: stabilize, level: level);
  if (fx == null) return videoFilter;
  if (videoFilter.isEmpty) return fx;
  return '$videoFilter,$fx';
}

String _quote(String path) {
  if (Platform.isWindows) {
    return '"${path.replaceAll('"', r'\"')}"';
  }
  return "'${path.replaceAll("'", r"'\''")}'";
}

bool _isValidBake(File file) {
  try {
    return file.existsSync() && file.lengthSync() > 1024;
  } catch (_) {
    return false;
  }
}

Future<bool> _runFfmpeg(String command) async {
  final completer = Completer<bool>();
  int? sessionId;
  try {
    final session = await FFmpegKit.executeAsync(command, (completed) async {
      final code = await completed.getReturnCode();
      if (!completer.isCompleted) {
        completer.complete(ReturnCode.isSuccess(code));
      }
    });
    sessionId = session.getSessionId();
    return await completer.future.timeout(const Duration(seconds: 180));
  } on TimeoutException {
    try {
      if (sessionId != null) {
        await FFmpegKit.cancel(sessionId);
      } else {
        await FFmpegKit.cancel();
      }
    } catch (_) {}
    return false;
  } catch (_) {
    return false;
  }
}

Future<bool> _bakeDeshake({
  required String quotedIn,
  required String quotedOut,
  required StabilizeLevel level,
}) {
  final r = level.deshakeRadius;
  final cmd = [
    '-y',
    '-i',
    quotedIn,
    '-vf',
    'deshake=rx=$r:ry=$r,format=yuv420p',
    '-c:v',
    'libx264',
    '-preset',
    'veryfast',
    '-crf',
    '22',
    '-pix_fmt',
    'yuv420p',
    '-c:a',
    'aac',
    '-b:a',
    '128k',
    '-movflags',
    '+faststart',
    quotedOut,
  ].join(' ');
  return _runFfmpeg(cmd);
}

Future<bool> _bakeVidstab({
  required String quotedIn,
  required String quotedOut,
  required String trfPath,
  required StabilizeLevel level,
}) async {
  final detect = [
    '-y',
    '-i',
    quotedIn,
    '-vf',
    "vidstabdetect=shakiness=${level.shakiness}:accuracy=15:result='${trfPath.replaceAll("'", r"'\''")}'",
    '-f',
    'null',
    '-',
  ].join(' ');
  if (!await _runFfmpeg(detect)) return false;
  if (!File(trfPath).existsSync()) return false;

  final transform = [
    '-y',
    '-i',
    quotedIn,
    '-vf',
    "vidstabtransform=input='${trfPath.replaceAll("'", r"'\''")}':zoom=1:smoothing=${level.smoothing},"
        'unsharp=5:5:0.8:3:3:0.4,format=yuv420p',
    '-c:v',
    'libx264',
    '-preset',
    'veryfast',
    '-crf',
    '22',
    '-pix_fmt',
    'yuv420p',
    '-c:a',
    'aac',
    '-b:a',
    '128k',
    '-movflags',
    '+faststart',
    quotedOut,
  ].join(' ');
  return _runFfmpeg(transform);
}

/// Bakes a full-length stabilized MP4 for [clip] (preview + export).
///
/// Tries `vidstab` two-pass, then `deshake`. Returns the cache path or null.
Future<String?> bakeStabilizeClip({
  required String projectId,
  required VideoClip clip,
  StabilizeLevel level = StabilizeLevel.standard,
}) async {
  if (level == StabilizeLevel.original) return null;
  final input = clip.sourcePath.trim();
  if (input.isEmpty || !File(input).existsSync()) return null;

  final outPath = await stabilizeCachePathForClip(
    projectId: projectId,
    clip: clip,
    level: level,
  );
  final existing = File(outPath);
  if (_isValidBake(existing)) {
    VideoClip.registerValidCachePath(outPath);
    return outPath;
  }

  final dir = await stabilizeCacheDirectory(projectId);
  final trfPath = p.join(dir.path, 'stabilize_${clip.id}_${level.name}.trf');
  final quotedIn = _quote(input);
  final quotedOut = _quote(outPath);

  if (await _bakeVidstab(
        quotedIn: quotedIn,
        quotedOut: quotedOut,
        trfPath: trfPath,
        level: level,
      ) &&
      _isValidBake(existing)) {
    VideoClip.registerValidCachePath(outPath);
    return outPath;
  }
  try {
    if (existing.existsSync()) await existing.delete();
  } catch (_) {}

  if (await _bakeDeshake(
        quotedIn: quotedIn,
        quotedOut: quotedOut,
        level: level,
      ) &&
      _isValidBake(existing)) {
    VideoClip.registerValidCachePath(outPath);
    return outPath;
  }
  try {
    if (existing.existsSync()) await existing.delete();
  } catch (_) {}

  VideoClip.invalidateCachePath(outPath);
  return null;
}
