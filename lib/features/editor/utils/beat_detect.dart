// Beat / onset detection over the timeline waveform envelope.
//
// Runs on the same peak envelope the timeline already draws (see
// [WaveformPeaks]), so no extra decode is needed. At the default 50 peaks per
// second one sample is 20 ms, which comfortably resolves beats — even 200 BPM
// leaves 300 ms (15 samples) between hits.

import 'dart:math' as math;
import 'dart:typed_data';

/// Slowest tempo we try to recognise.
const double kMinBeatBpm = 60;

/// Fastest tempo we try to recognise.
const double kMaxBeatBpm = 200;

/// Two onsets closer than this are treated as one hit.
///
/// Derived from [kMaxBeatBpm]: at 200 BPM beats are 300 ms apart, so anything
/// tighter is a flam or noise rather than a separate beat.
const int kMinBeatSpacingMs = 260;

/// Why a beat analysis produced the beats it did — drives what the UI says.
enum BeatDetectionStatus {
  /// Beats were found.
  ok,

  /// The audio could not be read, so nothing was analysed.
  noAudio,

  /// The track is silent, or so quiet that nothing stands out as a hit.
  silent,

  /// Audio was analysed fine, but no hit cleared the threshold.
  noBeats,

  /// Reading the audio took too long and was abandoned.
  timedOut,
}

/// Beats found in one audio source, plus the tempo they imply.
class BeatAnalysis {
  /// Creates a [BeatAnalysis].
  const BeatAnalysis({
    required this.beatMs,
    required this.bpm,
    required this.durationMs,
    this.status = BeatDetectionStatus.ok,
  });

  /// Nothing detected — used while loading and for unreadable audio.
  static const empty = BeatAnalysis(
    beatMs: [],
    bpm: 0,
    durationMs: 0,
    status: BeatDetectionStatus.noAudio,
  );

  /// Beat positions in milliseconds from the start of the analysed audio.
  final List<int> beatMs;

  /// Estimated tempo, or `0` when the signal was too irregular to call.
  final double bpm;

  /// Length of the analysed audio.
  final int durationMs;

  /// Why this result looks the way it does.
  final BeatDetectionStatus status;

  bool get isEmpty => beatMs.isEmpty;

  /// Tempo rounded for display, or `null` when unknown.
  int? get displayBpm => bpm <= 0 ? null : bpm.round();
}

/// Finds beats in [peaks], an amplitude envelope sampled at
/// [samplesPerSecond].
///
/// [sensitivity] runs 0…1: raise it to catch softer hits, lower it to keep
/// only the strong ones. [durationMs] is the real length of the audio, used to
/// convert sample indices back into milliseconds.
BeatAnalysis detectBeats({
  required Float32List peaks,
  required int samplesPerSecond,
  required int durationMs,
  double sensitivity = 0.5,
}) {
  if (peaks.length < 8 || samplesPerSecond <= 0 || durationMs <= 0) {
    return BeatAnalysis.empty;
  }

  final msPerSample = durationMs / peaks.length;
  // Only a light smooth: a kick spans one or two samples at 50 Hz, so a wider
  // window would average the very transients we are trying to find.
  final envelope = _smooth(peaks, 1);
  final flux = _onsetStrength(envelope);
  if (flux.isEmpty) return BeatAnalysis.empty;

  if (_isSilent(peaks)) {
    return BeatAnalysis(
      beatMs: const [],
      bpm: 0,
      durationMs: durationMs,
      status: BeatDetectionStatus.silent,
    );
  }

  // A window of roughly half a second decides what counts as "louder than
  // usual right here", so a quiet passage still yields its own beats.
  final windowSamples = math.max(5, (samplesPerSecond * 0.5).round());
  final clamped = sensitivity.clamp(0.0, 1.0);
  // High sensitivity → threshold sits closer to the local average.
  final multiplier = 2.2 - (clamped * 1.15);

  final onsets = _pickPeaks(
    flux: flux,
    windowSamples: windowSamples,
    multiplier: multiplier,
  );
  if (onsets.isEmpty) {
    return BeatAnalysis(
      beatMs: const [],
      bpm: 0,
      durationMs: durationMs,
      status: BeatDetectionStatus.noBeats,
    );
  }

  final spaced = _enforceSpacing(
    onsets: onsets,
    flux: flux,
    msPerSample: msPerSample,
    minSpacingMs: kMinBeatSpacingMs,
  );

  final beatMs = <int>[
    for (final index in spaced)
      (index * msPerSample).round().clamp(0, durationMs),
  ];

  return BeatAnalysis(
    beatMs: beatMs,
    bpm: _estimateBpm(
      flux: flux,
      samplesPerSecond: peaks.length / (durationMs / 1000),
    ),
    durationMs: durationMs,
    status: beatMs.isEmpty
        ? BeatDetectionStatus.noBeats
        : BeatDetectionStatus.ok,
  );
}

/// True when nothing in [peaks] is loud enough to be a hit.
bool _isSilent(Float32List peaks) {
  for (final value in peaks) {
    if (value > 0.02) return false;
  }
  return true;
}

/// Moving average over [radius] samples on each side.
Float32List _smooth(Float32List input, int radius) {
  if (radius <= 0) return input;
  final out = Float32List(input.length);
  for (var i = 0; i < input.length; i++) {
    final start = math.max(0, i - radius);
    final end = math.min(input.length - 1, i + radius);
    var sum = 0.0;
    for (var j = start; j <= end; j++) {
      sum += input[j];
    }
    out[i] = sum / (end - start + 1);
  }
  return out;
}

/// Half-wave rectified difference — energy going *up* is what we hear as a hit.
Float32List _onsetStrength(Float32List envelope) {
  if (envelope.length < 2) return Float32List(0);
  final flux = Float32List(envelope.length);
  for (var i = 1; i < envelope.length; i++) {
    final rise = envelope[i] - envelope[i - 1];
    flux[i] = rise > 0 ? rise : 0;
  }
  return flux;
}

/// Local maxima that also clear an adaptive loudness threshold.
List<int> _pickPeaks({
  required Float32List flux,
  required int windowSamples,
  required double multiplier,
}) {
  // Ignore a track whose "onsets" are all rounding noise.
  var globalMax = 0.0;
  for (final value in flux) {
    if (value > globalMax) globalMax = value;
  }
  if (globalMax < 0.005) return const [];
  final floor = globalMax * 0.08;

  final onsets = <int>[];
  for (var i = 1; i < flux.length - 1; i++) {
    final value = flux[i];
    if (value < floor) continue;
    if (value < flux[i - 1] || value < flux[i + 1]) continue;

    final start = math.max(0, i - windowSamples);
    final end = math.min(flux.length - 1, i + windowSamples);
    var sum = 0.0;
    for (var j = start; j <= end; j++) {
      sum += flux[j];
    }
    final localMean = sum / (end - start + 1);
    if (value >= localMean * multiplier) {
      onsets.add(i);
    }
  }
  return onsets;
}

/// Collapses onsets that land within [minSpacingMs], keeping the loudest.
List<int> _enforceSpacing({
  required List<int> onsets,
  required Float32List flux,
  required double msPerSample,
  required int minSpacingMs,
}) {
  if (onsets.isEmpty) return const [];
  final minSamples = (minSpacingMs / msPerSample).ceil();

  final kept = <int>[onsets.first];
  for (final index in onsets.skip(1)) {
    final last = kept.last;
    if (index - last >= minSamples) {
      kept.add(index);
      continue;
    }
    if (flux[index] > flux[last]) {
      kept[kept.length - 1] = index;
    }
  }
  return kept;
}

/// Autocorrelates the onset signal and reads the tempo off the strongest lag.
///
/// Autocorrelation is used instead of averaging gaps between detected beats
/// because it survives missed and doubled hits — a dropped beat shifts an
/// average, but barely dents the correlation peak.
double _estimateBpm({
  required Float32List flux,
  required double samplesPerSecond,
}) {
  if (flux.length < 16 || samplesPerSecond <= 0) return 0;

  final minLag = math.max(1, (samplesPerSecond * 60 / kMaxBeatBpm).floor());
  final maxLag = math.min(
    flux.length ~/ 2,
    (samplesPerSecond * 60 / kMinBeatBpm).ceil(),
  );
  if (maxLag <= minLag) return 0;

  var bestLag = 0;
  var bestScore = 0.0;
  var totalScore = 0.0;
  var lagCount = 0;

  for (var lag = minLag; lag <= maxLag; lag++) {
    var score = 0.0;
    for (var i = lag; i < flux.length; i++) {
      score += flux[i] * flux[i - lag];
    }
    score /= flux.length - lag;
    totalScore += score;
    lagCount++;
    if (score > bestScore) {
      bestScore = score;
      bestLag = lag;
    }
  }

  if (bestLag == 0 || lagCount == 0) return 0;

  // A flat correlation curve means no real periodicity, just noise.
  final meanScore = totalScore / lagCount;
  if (meanScore <= 0 || bestScore < meanScore * 1.6) return 0;

  return 60 * samplesPerSecond / bestLag;
}

/// Keeps only beats inside `[fromMs, toMs)` and rebases them to `fromMs`.
///
/// Used to map whole-file beats onto a trimmed clip.
List<int> beatsInWindow({
  required List<int> beatMs,
  required int fromMs,
  required int toMs,
}) {
  if (toMs <= fromMs) return const [];
  return [
    for (final beat in beatMs)
      if (beat >= fromMs && beat < toMs) beat - fromMs,
  ];
}
