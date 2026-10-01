// Riverpod wiring for beat detection on timeline audio.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../utils/beat_detect.dart';
import '../utils/waveform_peaks.dart';
import 'waveform_provider.dart';

/// Longest the Beat panel will wait for audio before giving up.
const kBeatAnalysisDeadline = Duration(seconds: 60);

/// Identifies one beat analysis run so results are cached per source + setting.
@immutable
class BeatAnalysisKey {
  const BeatAnalysisKey({required this.path, required this.sensitivity});

  /// Audio or video file to analyse.
  final String path;

  /// Detection sensitivity, 0…1.
  ///
  /// Quantised by the UI before it reaches here so a slider drag does not
  /// spawn a new analysis on every frame.
  final double sensitivity;

  @override
  bool operator ==(Object other) {
    return other is BeatAnalysisKey &&
        other.path == path &&
        other.sensitivity == sensitivity;
  }

  @override
  int get hashCode => Object.hash(path, sensitivity);
}

/// Beats for a whole source file, in milliseconds from the file start.
///
/// Reuses the waveform envelope the timeline already loads, so asking for
/// beats on a track that is drawn costs no extra decode.
final beatAnalysisProvider = FutureProvider.autoDispose
    .family<BeatAnalysis, BeatAnalysisKey>((ref, key) async {
      if (key.path.trim().isEmpty) return BeatAnalysis.empty;

      final WaveformPeaks peaks;
      try {
        // A last-resort deadline. The waveform layers have their own timeouts,
        // so reaching this means something below stalled unexpectedly — the
        // panel must still get an answer rather than spinning forever.
        peaks = await ref
            .watch(sourceWaveformProvider(key.path).future)
            .timeout(kBeatAnalysisDeadline);
      } on TimeoutException {
        return const BeatAnalysis(
          beatMs: [],
          bpm: 0,
          durationMs: 0,
          status: BeatDetectionStatus.timedOut,
        );
      }

      // Reports noAudio, which the panel turns into an actionable message.
      if (!peaks.isUsable) return BeatAnalysis.empty;

      return detectBeats(
        peaks: peaks.peaks,
        samplesPerSecond: peaks.samplesPerSecond,
        durationMs: peaks.durationMs,
        sensitivity: key.sensitivity,
      );
    });

/// Beat sensitivity chosen in the Beat panel, per audio track.
///
/// Not auto-disposed: the timeline lane and the Beat panel both read it, and
/// the value must survive the panel closing so markers keep their setting.
final beatSensitivityProvider = StateProvider.family<double, String>(
  (ref, trackId) => 0.5,
);
