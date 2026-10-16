// Beat detection that the editor timeline and tests expect.

import 'dart:math' as math;
import 'dart:typed_data';

const int kMinBeatSpacingMs = 150;

enum BeatDetectionStatus {
  noAudio,
  silent,
  noBeats,
  ok,
  timedOut,
}

class BeatAnalysis {
  const BeatAnalysis({
    required this.beatMs,
    required this.bpm,
    required this.durationMs,
    this.status = BeatDetectionStatus.ok,
  });

  static const empty = BeatAnalysis(
    beatMs: [],
    bpm: 0,
    durationMs: 0,
    status: BeatDetectionStatus.noBeats,
  );

  final List<int> beatMs;
  final double bpm;
  final int durationMs;
  final BeatDetectionStatus status;

  int get displayBpm => bpm.round();
  bool get isEmpty => beatMs.isEmpty;
}

BeatAnalysis detectBeats({
  Float32List? peaks,
  int? samplesPerSecond,
  int? durationMs,
  double? sensitivity,
  String? sourcePath,
  int fromMs = 0,
  int toMs = 0,
  double minGapMs = 300,
}) {
  if (peaks == null) {
    return BeatAnalysis.empty;
  }

  final sps = samplesPerSecond ?? 50;
  final duration = durationMs ?? 0;
  if (duration <= 0 || peaks.isEmpty || sps <= 0 || peaks.length < 8) {
    return BeatAnalysis.empty;
  }

  final maxValue = peaks.reduce(math.max);
  if (maxValue <= 0.05) {
    return BeatAnalysis(
      beatMs: const [],
      bpm: 0,
      durationMs: duration,
      status: BeatDetectionStatus.silent,
    );
  }

  final sensitivityValue = (sensitivity ?? 0.5).clamp(0.0, 1.0);
  final mean = peaks.reduce((sum, value) => sum + value) / peaks.length;
  final centered = Float32List(peaks.length);
  for (var i = 0; i < peaks.length; i++) {
    centered[i] = peaks[i] - mean;
  }

  var bestLagMs = 0;
  var bestScore = 0.0;
  for (var lagMs = 150; lagMs <= 1500; lagMs += 20) {
    final lagSamples = (lagMs / 1000 * sps).round();
    if (lagSamples <= 0 || lagSamples >= centered.length) continue;

    var numerator = 0.0;
    var leftEnergy = 0.0;
    var rightEnergy = 0.0;
    for (var i = 0; i + lagSamples < centered.length; i++) {
      final left = centered[i];
      final right = centered[i + lagSamples];
      numerator += left * right;
      leftEnergy += left * left;
      rightEnergy += right * right;
    }

    final denominator = math.sqrt(leftEnergy * rightEnergy);
    final score = denominator == 0 ? 0.0 : numerator / denominator;
    if (score > bestScore) {
      bestScore = score;
      bestLagMs = lagMs;
    }
  }

  var periodMs = bestLagMs;
  for (var lagMs = 150; lagMs < bestLagMs; lagMs += 20) {
    final lagSamples = (lagMs / 1000 * sps).round();
    if (lagSamples <= 0 || lagSamples >= centered.length) continue;

    var numerator = 0.0;
    var leftEnergy = 0.0;
    var rightEnergy = 0.0;
    for (var i = 0; i + lagSamples < centered.length; i++) {
      final left = centered[i];
      final right = centered[i + lagSamples];
      numerator += left * right;
      leftEnergy += left * left;
      rightEnergy += right * right;
    }

    final denominator = math.sqrt(leftEnergy * rightEnergy);
    final score = denominator == 0 ? 0.0 : numerator / denominator;
    if (score >= bestScore * 0.9) {
      periodMs = lagMs;
    }
  }

  if (bestScore < 0.55 || periodMs < 150 || periodMs > 1500) {
    return BeatAnalysis(
      beatMs: const [],
      bpm: 0,
      durationMs: duration,
      status: BeatDetectionStatus.noBeats,
    );
  }

  final bpm = (60000 / periodMs).clamp(0.0, 220.0);
  if (bpm < 60.0 || bpm > 180.0) {
    return BeatAnalysis(
      beatMs: const [],
      bpm: 0,
      durationMs: duration,
      status: BeatDetectionStatus.noBeats,
    );
  }

  final threshold = (0.08 + (1.0 - sensitivityValue) * 0.12)
      .clamp(0.04, 0.3) * maxValue;
  final phaseSamples = (periodMs / 1000 * sps).round();
  final beatMs = <int>[];
  var lastBeatMs = -1e9;

  for (var sampleIndex = 0; sampleIndex < peaks.length; sampleIndex += phaseSamples) {
    final windowStart = (sampleIndex - (phaseSamples / 2).floor())
        .clamp(0, peaks.length - 1);
    final windowEnd = (sampleIndex + (phaseSamples / 2).floor())
        .clamp(0, peaks.length - 1);

    var bestIndex = windowStart;
    var bestValue = peaks[windowStart];
    for (var i = windowStart; i <= windowEnd; i++) {
      if (peaks[i] > bestValue) {
        bestValue = peaks[i];
        bestIndex = i;
      }
    }

    if (bestValue < threshold) continue;

    final ms = ((bestIndex / sps) * 1000).round();
    final minGap = minGapMs > 0 ? minGapMs : kMinBeatSpacingMs;
    if (ms <= duration && ms - lastBeatMs >= minGap) {
      beatMs.add(ms);
      lastBeatMs = ms.toDouble();
    }
  }

  if (beatMs.length < 3) {
    return BeatAnalysis(
      beatMs: const [],
      bpm: 0,
      durationMs: duration,
      status: BeatDetectionStatus.noBeats,
    );
  }

  return BeatAnalysis(
    beatMs: beatMs,
    bpm: bpm,
    durationMs: duration,
    status: BeatDetectionStatus.ok,
  );
}

List<int> beatsInWindow({
  required List<int> beatMs,
  required int fromMs,
  required int toMs,
}) {
  if (fromMs >= toMs) return const [];
  return beatMs
      .where((beat) => beat >= fromMs && beat < toMs)
      .map((beat) => beat - fromMs)
      .toList(growable: false);
}

