// FFmpeg scene-change detection → suggested cut points, used by "Scene
// Cut". Same approach as silence_detect.dart (run ffmpeg, parse its log
// output) — here using the `select='gt(scene,THRESHOLD)'` + `showinfo`
// filter pair, ffmpeg's standard scene-change heuristic.

import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';

final _kPtsTimePattern = RegExp(r'pts_time:\s*([\d.]+)');

/// Detects scene changes in [sourcePath] between [fromMs] and [toMs] and
/// returns each cut point as an absolute position (ms from file start) —
/// NOT including [fromMs]/[toMs] themselves, only interior cuts. [threshold]
/// is ffmpeg's own 0..1 scene-change score; higher = only stronger cuts
/// count (0.3-0.4 is ffmpeg's usual sweet spot for real scene changes vs.
/// camera shake/fast motion).
Future<List<int>> detectSceneChanges({
  required String sourcePath,
  required int fromMs,
  required int toMs,
  double threshold = 0.4,
}) async {
  if (!File(sourcePath).existsSync()) return const [];
  final spanMs = toMs - fromMs;
  if (spanMs <= 0) return const [];

  final command = [
    '-hide_banner',
    '-nostats',
    '-ss',
    (fromMs / 1000).toStringAsFixed(3),
    '-t',
    (spanMs / 1000).toStringAsFixed(3),
    '-i',
    _quote(sourcePath),
    '-vf',
    "select='gt(scene,$threshold)',showinfo",
    '-an',
    '-f',
    'null',
    '-',
  ].join(' ');

  final logs = await _runAndCollectLogs(command);
  if (logs == null) return const [];

  final cuts = <int>[];
  for (final line in logs.split('\n')) {
    if (!line.contains('Parsed_showinfo')) continue;
    final match = _kPtsTimePattern.firstMatch(line);
    if (match == null) continue;
    final relativeSec = double.tryParse(match.group(1)!);
    if (relativeSec == null) continue;
    final absoluteMs = fromMs + (relativeSec * 1000).round();
    // showinfo logs the frame AT the cut, which is itself inside the new
    // scene — skip anything within 300ms of either edge so a detected
    // "cut" doesn't produce a sliver first/last piece.
    if (absoluteMs - fromMs < 300 || toMs - absoluteMs < 300) continue;
    cuts.add(absoluteMs);
  }
  cuts.sort();
  return cuts;
}

Future<String?> _runAndCollectLogs(String command) async {
  final completer = Completer<String?>();
  await FFmpegKit.executeAsync(command, (session) async {
    if (completer.isCompleted) return;
    try {
      completer.complete(await session.getAllLogsAsString());
    } catch (_) {
      completer.complete(null);
    }
  });
  return completer.future.timeout(
    const Duration(seconds: 120),
    onTimeout: () => null,
  );
}

String _quote(String path) {
  if (Platform.isWindows) {
    return '"${path.replaceAll('"', r'\"')}"';
  }
  return "'${path.replaceAll("'", r"'\''")}'";
}
