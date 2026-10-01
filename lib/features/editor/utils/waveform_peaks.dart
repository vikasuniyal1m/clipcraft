// Peak arrays for timeline audio waveform rendering.

import 'dart:math' as math;
import 'dart:typed_data';

/// Default timeline resolution (~50 samples/sec).
const kWaveformSamplesPerSecond = 50;

/// Normalized mono peaks for one audio/video source file.
class WaveformPeaks {
  WaveformPeaks({
    required this.peaks,
    required this.durationMs,
    required this.samplesPerSecond,
  });

  /// Empty placeholder used while loading / on failure.
  static final empty = WaveformPeaks(
    peaks: Float32List(0),
    durationMs: 0,
    samplesPerSecond: kWaveformSamplesPerSecond,
  );

  /// Amplitudes in `[0, 1]`.
  final Float32List peaks;

  /// Source media duration covered by [peaks].
  final int durationMs;

  /// Samples per second of source time used when building [peaks].
  final int samplesPerSecond;

  int get length => peaks.length;

  bool get isEmpty => peaks.isEmpty;

  /// True when these peaks can actually be drawn or analysed.
  ///
  /// A generator can hand back samples with no duration attached (some
  /// containers carry no duration in their track format), which is useless
  /// because peaks cannot be mapped back onto the timeline.
  bool get isUsable =>
      peaks.isNotEmpty && durationMs > 0 && samplesPerSecond > 0;
}

/// Slices [source] peaks to the trim window `[trimStartMs, trimEndMs)`.
Float32List sliceWaveformPeaks({
  required WaveformPeaks source,
  required int trimStartMs,
  required int trimEndMs,
}) {
  if (source.isEmpty || source.durationMs <= 0) {
    return Float32List(0);
  }
  final start = trimStartMs.clamp(0, source.durationMs);
  final end = trimEndMs.clamp(start, source.durationMs);
  if (end <= start) return Float32List(0);

  final startIdx =
      ((start / source.durationMs) * source.length).floor().clamp(0, source.length);
  final endIdx =
      ((end / source.durationMs) * source.length).ceil().clamp(startIdx, source.length);
  if (endIdx <= startIdx) return Float32List(0);
  return Float32List.fromList(source.peaks.sublist(startIdx, endIdx));
}

/// Builds mono peaks from interleaved little-endian PCM s16 samples.
Float32List peaksFromPcmS16le({
  required Uint8List pcmBytes,
  required int sampleRate,
  required int samplesPerSecond,
}) {
  if (pcmBytes.length < 2 || sampleRate <= 0 || samplesPerSecond <= 0) {
    return Float32List(0);
  }
  final sampleCount = pcmBytes.length ~/ 2;
  final durationSec = sampleCount / sampleRate;
  final peakCount = math.max(1, (durationSec * samplesPerSecond).round());
  final samplesPerBucket = sampleCount / peakCount;
  final peaks = Float32List(peakCount);

  for (var i = 0; i < peakCount; i++) {
    final start = (i * samplesPerBucket).floor();
    final end = math.min(sampleCount, ((i + 1) * samplesPerBucket).ceil());
    var maxAbs = 0;
    for (var s = start; s < end; s++) {
      final offset = s * 2;
      final lo = pcmBytes[offset];
      final hi = pcmBytes[offset + 1];
      var sample = lo | (hi << 8);
      if (sample & 0x8000 != 0) sample -= 0x10000;
      final abs = sample.abs();
      if (abs > maxAbs) maxAbs = abs;
    }
    peaks[i] = (maxAbs / 32768.0).clamp(0.0, 1.0);
  }
  return peaks;
}

/// Resamples [peaks] to exactly [targetCount] bars (max-pool).
Float32List resamplePeaks(Float32List peaks, int targetCount) {
  if (targetCount <= 0) return Float32List(0);
  if (peaks.isEmpty) return Float32List(targetCount);
  if (peaks.length == targetCount) return peaks;

  final out = Float32List(targetCount);
  final ratio = peaks.length / targetCount;
  for (var i = 0; i < targetCount; i++) {
    final start = (i * ratio).floor();
    final end = ((i + 1) * ratio).ceil().clamp(start + 1, peaks.length);
    var max = 0.0;
    for (var j = start; j < end; j++) {
      if (peaks[j] > max) max = peaks[j];
    }
    out[i] = max;
  }
  return out;
}
