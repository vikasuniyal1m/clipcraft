import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_starter_kit/features/editor/utils/beat_detect.dart';
import 'package:flutter_test/flutter_test.dart';

const _sps = 50;

/// Builds an envelope with a decaying hit every [periodMs].
Float32List _pulseTrain({
  required int durationMs,
  required int periodMs,
  double amplitude = 1.0,
  double noise = 0.0,
  int seed = 7,
}) {
  final count = (durationMs / 1000 * _sps).round();
  final peaks = Float32List(count);
  final random = math.Random(seed);
  final periodSamples = periodMs / 1000 * _sps;

  for (var i = 0; i < count; i++) {
    // Distance to the most recent pulse, in samples.
    final sincePulse = i % periodSamples;
    // Sharp attack, exponential decay — how a drum hit reads on an envelope.
    final value = amplitude * math.exp(-sincePulse / 2.2);
    peaks[i] = (value + random.nextDouble() * noise).clamp(0.0, 1.0);
  }
  return peaks;
}

BeatAnalysis _analyze(Float32List peaks, int durationMs, {double? sensitivity}) {
  return detectBeats(
    peaks: peaks,
    samplesPerSecond: _sps,
    durationMs: durationMs,
    sensitivity: sensitivity ?? 0.5,
  );
}

void main() {
  group('detectBeats guards', () {
    test('returns empty for too-short input', () {
      expect(
        _analyze(Float32List(4), 100).isEmpty,
        isTrue,
      );
    });

    test('returns empty for silence', () {
      expect(_analyze(Float32List(500), 10000).isEmpty, isTrue);
    });

    test('returns empty for a flat non-silent tone', () {
      final flat = Float32List.fromList(List.filled(500, 0.6));
      expect(_analyze(flat, 10000).isEmpty, isTrue);
    });

    test('returns empty when duration is unknown', () {
      final peaks = _pulseTrain(durationMs: 8000, periodMs: 500);
      expect(
        detectBeats(peaks: peaks, samplesPerSecond: _sps, durationMs: 0).isEmpty,
        isTrue,
      );
    });
  });

  group('detectBeats on a clean pulse train', () {
    test('finds one beat per pulse at 120 BPM', () {
      const durationMs = 8000;
      final peaks = _pulseTrain(durationMs: durationMs, periodMs: 500);
      final result = _analyze(peaks, durationMs);

      // 8 s at 500 ms spacing = 16 pulses; allow the edges to be missed.
      expect(result.beatMs.length, inInclusiveRange(14, 16));
    });

    test('reports the right tempo at 120 BPM', () {
      const durationMs = 8000;
      final peaks = _pulseTrain(durationMs: durationMs, periodMs: 500);
      expect(_analyze(peaks, durationMs).bpm, closeTo(120, 6));
    });

    test('reports the right tempo at 90 BPM', () {
      const durationMs = 12000;
      final peaks = _pulseTrain(durationMs: durationMs, periodMs: 666);
      expect(_analyze(peaks, durationMs).bpm, closeTo(90, 6));
    });

    test('spaces detected beats about one period apart', () {
      const durationMs = 8000;
      final peaks = _pulseTrain(durationMs: durationMs, periodMs: 500);
      final beats = _analyze(peaks, durationMs).beatMs;

      for (var i = 1; i < beats.length; i++) {
        expect(beats[i] - beats[i - 1], closeTo(500, 60));
      }
    });

    test('beats stay inside the audio duration and ascend', () {
      const durationMs = 8000;
      final peaks = _pulseTrain(durationMs: durationMs, periodMs: 500);
      final beats = _analyze(peaks, durationMs).beatMs;

      expect(beats.first, greaterThanOrEqualTo(0));
      expect(beats.last, lessThanOrEqualTo(durationMs));
      for (var i = 1; i < beats.length; i++) {
        expect(beats[i], greaterThan(beats[i - 1]));
      }
    });

    test('never returns beats closer than the minimum spacing', () {
      const durationMs = 10000;
      // 150 ms is faster than kMinBeatSpacingMs, so hits must be collapsed.
      final peaks = _pulseTrain(durationMs: durationMs, periodMs: 150);
      final beats = _analyze(peaks, durationMs, sensitivity: 1).beatMs;

      for (var i = 1; i < beats.length; i++) {
        expect(
          beats[i] - beats[i - 1],
          greaterThanOrEqualTo(kMinBeatSpacingMs - 20),
        );
      }
    });
  });

  group('detectBeats robustness', () {
    test('still finds the tempo with noise on top', () {
      const durationMs = 12000;
      final peaks = _pulseTrain(
        durationMs: durationMs,
        periodMs: 500,
        noise: 0.18,
      );
      expect(_analyze(peaks, durationMs).bpm, closeTo(120, 8));
    });

    test('finds beats in a quiet passage too', () {
      const durationMs = 12000;
      final loud = _pulseTrain(durationMs: durationMs ~/ 2, periodMs: 500);
      final quiet = _pulseTrain(
        durationMs: durationMs ~/ 2,
        periodMs: 500,
        amplitude: 0.15,
      );
      final peaks = Float32List.fromList([...loud, ...quiet]);
      final beats = _analyze(peaks, durationMs).beatMs;

      final inQuietHalf = beats.where((ms) => ms > durationMs / 2).length;
      expect(inQuietHalf, greaterThan(4));
    });

    test('higher sensitivity never finds fewer beats', () {
      const durationMs = 12000;
      final peaks = _pulseTrain(
        durationMs: durationMs,
        periodMs: 500,
        noise: 0.25,
      );

      final low = _analyze(peaks, durationMs, sensitivity: 0.1).beatMs.length;
      final high = _analyze(peaks, durationMs, sensitivity: 0.9).beatMs.length;
      expect(high, greaterThanOrEqualTo(low));
    });

    test('gives no tempo for arrhythmic noise', () {
      final random = math.Random(3);
      final peaks = Float32List.fromList(
        List.generate(600, (_) => random.nextDouble()),
      );
      expect(_analyze(peaks, 12000).bpm, 0);
    });
  });

  group('beatsInWindow', () {
    const beats = [100, 500, 900, 1400, 2000];

    test('keeps beats inside the window and rebases them', () {
      expect(
        beatsInWindow(beatMs: beats, fromMs: 500, toMs: 1500),
        [0, 400, 900],
      );
    });

    test('excludes the end bound', () {
      expect(beatsInWindow(beatMs: beats, fromMs: 0, toMs: 900), [100, 500]);
    });

    test('returns empty for an inverted window', () {
      expect(beatsInWindow(beatMs: beats, fromMs: 900, toMs: 100), isEmpty);
    });
  });
}
