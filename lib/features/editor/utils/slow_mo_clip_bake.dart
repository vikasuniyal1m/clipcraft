// Bakes a trimmed clip segment into a 60fps optical-flow interpolated MP4
// so slow-motion preview playback (< 1.0x) plays smoothly without choppy
// frame duplication. Export applies full `minterpolate` after `setpts`.

import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;

import '../../../core/services/cache_cleanup_service.dart';
import '../../projects/models/video_clip.dart';

/// Cache directory for smooth slow-mo preview media (excluded from OS backups).
Future<Directory> smoothSlowMoCacheDirectory(String projectId) =>
    editorProjectCacheDirectory('editor_slowmo', projectId);

/// Deterministic cache path for [clip]'s current trim window.
Future<String> smoothSlowMoCachePathForClip({
  required String projectId,
  required VideoClip clip,
}) async {
  final dir = await smoothSlowMoCacheDirectory(projectId);
  final name =
      'slowmo_${clip.id}_${clip.trimStartMs}_${clip.effectiveTrimEndMs}.mp4';
  return p.join(dir.path, name);
}

/// Builds the FFmpeg `minterpolate` filter string for optical-flow frame
/// interpolation (high-quality `mci` with `aobmc`/`vsbmc`, or fast `blend`
/// fallback for constrained FFmpeg builds).
String buildSmoothSlowMoFilter({
  int targetFps = 60,
  bool highQuality = true,
}) {
  final fps = targetFps.clamp(24, 120);
  if (highQuality) {
    return 'minterpolate=fps=$fps:mi_mode=mci:mc_mode=aobmc:vsbmc=1';
  }
  return 'minterpolate=fps=$fps:mi_mode=blend';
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
    return await completer.future.timeout(const Duration(seconds: 120));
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

/// Bakes a trimmed clip segment into a 60fps interpolated MP4 for smooth
/// slow-mo preview (preserving trimmed duration so `video_player` speed and
/// timeline scrubbing stay exact). Tries optical-flow `mci` first and falls
/// back safely to `blend` if unsupported.
Future<String?> bakeSmoothSlowMoPreview({
  required String projectId,
  required VideoClip clip,
  int targetFps = 60,
}) async {
  final input = clip.sourcePath.trim();
  if (input.isEmpty || !File(input).existsSync()) return null;
  final spanMs = clip.trimmedSourceDurationMs;
  if (spanMs < 80) return null;

  final outPath = await smoothSlowMoCachePathForClip(
    projectId: projectId,
    clip: clip,
  );
  final existing = File(outPath);
  if (_isValidBake(existing)) {
    VideoClip.registerValidCachePath(outPath);
    return outPath;
  }

  final start = _seconds(clip.trimStartMs);
  final dur = _seconds(spanMs);
  final quotedIn = _quote(input);
  final quotedOut = _quote(outPath);

  for (final highQuality in const [true, false]) {
    final vf =
        '${buildSmoothSlowMoFilter(targetFps: targetFps, highQuality: highQuality)},format=yuv420p';
    final cmd = [
      '-y',
      '-ss',
      start,
      '-t',
      dur,
      '-i',
      quotedIn,
      '-vf',
      vf,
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
      '-fflags',
      '+genpts',
      quotedOut,
    ].join(' ');

    if (await _runFfmpeg(cmd) && _isValidBake(existing)) {
      VideoClip.registerValidCachePath(outPath);
      return outPath;
    }
    try {
      if (existing.existsSync()) await existing.delete();
    } catch (_) {}
  }

  VideoClip.invalidateCachePath(outPath);
  return null;
}
