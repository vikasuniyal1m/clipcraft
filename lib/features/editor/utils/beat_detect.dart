// Rough beat/onset detection via local volume peaks — not true musical
// beat-tracking, but a reasonable proxy for "cut on a loud moment instead
// of mid-silence", using the same run-ffmpeg-parse-logs approach as
// silence_detect.dart / scene_detect.dart.

import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';

Future<List<int>> detectBeats({
  required String sourcePath,
  required int fromMs,
  required int toMs,
  double minGapMs = 300,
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
    '-af',
    'astats=metadata=1:reset=1,ametadata=print:key=lavfi.astats.Overall.RMS_level:file=-',
    '-f',
    'null',
    '-',
  ].join(' ');

  final logs = await _runAndCollectLogs(command);
  if (logs == null) return const [];

  final timePattern = RegExp(r'pts_time:([\d.]+)');
  final rmsPattern = RegExp(r'RMS_level=(-?[\d.]+|-inf)');
  final times = <double>[];
  final rmsValues = <double>[];
  double? pendingTime;
  for (final line in logs.split('\n')) {
    final t = timePattern.firstMatch(line);
    if (t != null) {
      pendingTime = double.tryParse(t.group(1)!);
      continue;
    }
    final r = rmsPattern.firstMatch(line);
    if (r != null && pendingTime != null) {
      final raw = r.group(1)!;
      final rms = raw == '-inf' ? -90.0 : (double.tryParse(raw) ?? -90.0);
      times.add(pendingTime!);
      rmsValues.add(rms);
      pendingTime = null;
    }
  }
  if (times.length < 3) return const [];

  final beats = <int>[];
  var lastBeatMs = -1e9;
  for (var i = 1; i < times.length - 1; i++) {
    final rms = rmsValues[i];
    if (rms > rmsValues[i - 1] && rms >= rmsValues[i + 1] && rms > -40) {
      final ms = fromMs + (times[i] * 1000).round();
      if (ms - lastBeatMs >= minGapMs) {
        beats.add(ms);
        lastBeatMs = ms.toDouble();
      }
    }
  }
  return beats;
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
