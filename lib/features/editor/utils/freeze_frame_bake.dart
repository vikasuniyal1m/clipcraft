// Bakes a single source frame into a short held-still MP4, reused as a
// normal [VideoClip] for both preview and export — same pattern as
// `reverse_clip_bake.dart`'s reversed-preview bake, so it flows through the
// existing per-clip render pipeline unchanged (no export filter-chain risk).

import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Cache directory for frozen-frame media.
Future<Directory> freezeCacheDirectory(String projectId) async {
  final docs = await getApplicationDocumentsDirectory();
  final dir = Directory(p.join(docs.path, 'editor_freeze', projectId));
  if (!dir.existsSync()) {
    await dir.create(recursive: true);
  }
  return dir;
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
    return await completer.future.timeout(const Duration(seconds: 60));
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

/// Bakes the frame at [atMs] in [sourcePath] into a silent, [holdMs]-long
/// held-still MP4 (video-only, matching the reverse preview bake). Returns
/// the cache file path, or null on failure.
Future<String?> bakeFreezeFrame({
  required String projectId,
  required String sourcePath,
  required int atMs,
  required int holdMs,
}) async {
  final input = sourcePath.trim();
  if (input.isEmpty || !File(input).existsSync() || holdMs < 200) {
    return null;
  }

  final dir = await freezeCacheDirectory(projectId);
  final outPath = p.join(dir.path, 'freeze_${atMs}_$holdMs.mp4');
  final existing = File(outPath);
  if (_isValidBake(existing)) return outPath;

  final atSec = _seconds(atMs < 0 ? 0 : atMs);
  final holdSec = _seconds(holdMs);
  final quotedIn = _quote(input);
  final quotedOut = _quote(outPath);

  // Grab exactly one frame at the target time, then `tpad` clones it for
  // the rest of the hold duration — the standard FFmpeg freeze-frame trick.
  final command = [
    '-y',
    '-ss',
    atSec,
    '-i',
    quotedIn,
    '-frames:v',
    '1',
    '-an',
    '-vf',
    'tpad=stop_mode=clone:stop_duration=$holdSec,format=yuv420p',
    '-r',
    '30',
    '-c:v',
    'libx264',
    '-preset',
    'ultrafast',
    '-crf',
    '20',
    '-pix_fmt',
    'yuv420p',
    '-movflags',
    '+faststart',
    quotedOut,
  ].join(' ');

  if (await _runFfmpeg(command) && _isValidBake(existing)) {
    return outPath;
  }

  try {
    if (existing.existsSync()) await existing.delete();
  } catch (_) {}
  return null;
}
