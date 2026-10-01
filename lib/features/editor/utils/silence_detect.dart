// FFmpeg `silencedetect` → silent time ranges, used by AI Cut.

import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';

/// A silent span inside a media file, in milliseconds from file start.
class SilenceRange {
  /// Creates a [SilenceRange].
  const SilenceRange({required this.startMs, required this.endMs});

  /// Where the silence begins (ms from file start).
  final int startMs;

  /// Where the silence ends (ms from file start).
  final int endMs;

  /// Length of the silent span.
  int get durationMs => endMs - startMs;
}

/// Runs `silencedetect` over [sourcePath] between [fromMs] and [toMs].
///
/// [noiseDb] is the loudness floor (more negative = only truly quiet parts
/// count) and [minSilenceMs] ignores short natural pauses. Returned ranges are
/// absolute positions in the source file. An empty list means "no silence
/// found" — callers cannot distinguish that from a failed probe, which is fine
/// because both outcomes mean "nothing to cut".
Future<List<SilenceRange>> detectSilence({
  required String sourcePath,
  required int fromMs,
  required int toMs,
  double noiseDb = -32,
  int minSilenceMs = 500,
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
    'silencedetect=noise=${noiseDb.toStringAsFixed(0)}dB:d=${(minSilenceMs / 1000).toStringAsFixed(2)}',
    '-vn',
    '-f',
    'null',
    '-',
  ].join(' ');

  final logs = await _runAndCollectLogs(command);
  if (logs == null) return const [];

  return _parseSilenceLogs(
    logs,
    offsetMs: fromMs,
    spanMs: spanMs,
    minSilenceMs: minSilenceMs,
  );
}

/// Inverts [silences] into the speech ranges within `fromMs … toMs`.
///
/// Segments shorter than [minSegmentMs] are dropped so AI Cut never produces
/// unplayably tiny clips.
List<({int startMs, int endMs})> speechRangesFromSilence({
  required List<SilenceRange> silences,
  required int fromMs,
  required int toMs,
  int minSegmentMs = 350,
  int paddingMs = 120,
}) {
  if (toMs <= fromMs) return const [];
  if (silences.isEmpty) {
    return [(startMs: fromMs, endMs: toMs)];
  }

  final sorted = [...silences]..sort((a, b) => a.startMs.compareTo(b.startMs));
  final ranges = <({int startMs, int endMs})>[];
  var cursor = fromMs;

  for (final silence in sorted) {
    // Keep a little air around speech so words are not clipped.
    final silenceStart = (silence.startMs + paddingMs).clamp(fromMs, toMs);
    final silenceEnd = (silence.endMs - paddingMs).clamp(fromMs, toMs);
    if (silenceStart > cursor) {
      ranges.add((startMs: cursor, endMs: silenceStart.toInt()));
    }
    if (silenceEnd > cursor) cursor = silenceEnd.toInt();
  }
  if (cursor < toMs) {
    ranges.add((startMs: cursor, endMs: toMs));
  }

  return ranges
      .where((range) => range.endMs - range.startMs >= minSegmentMs)
      .toList();
}

List<SilenceRange> _parseSilenceLogs(
  String logs, {
  required int offsetMs,
  required int spanMs,
  required int minSilenceMs,
}) {
  final startPattern = RegExp(r'silence_start:\s*(-?[\d.]+)');
  final endPattern = RegExp(r'silence_end:\s*(-?[\d.]+)');

  final starts = <double>[];
  final ends = <double>[];
  for (final line in logs.split('\n')) {
    final start = startPattern.firstMatch(line);
    if (start != null) {
      starts.add(double.tryParse(start.group(1) ?? '') ?? 0);
    }
    final end = endPattern.firstMatch(line);
    if (end != null) {
      ends.add(double.tryParse(end.group(1) ?? '') ?? 0);
    }
  }
  if (starts.isEmpty) return const [];

  final ranges = <SilenceRange>[];
  for (var i = 0; i < starts.length; i++) {
    final startMs = (starts[i] * 1000).round().clamp(0, spanMs);
    // A trailing silence has no matching end line — it runs to the tail.
    final endMs =
        i < ends.length ? (ends[i] * 1000).round().clamp(0, spanMs) : spanMs;
    if (endMs - startMs < minSilenceMs) continue;
    ranges.add(
      SilenceRange(startMs: offsetMs + startMs, endMs: offsetMs + endMs),
    );
  }
  return ranges;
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
