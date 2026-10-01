import 'dart:typed_data';

import 'package:flutter_starter_kit/features/editor/utils/waveform_peaks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('waveform peaks', () {
    test('peaksFromPcmS16le builds non-empty peaks from silence + spike', () {
      final bytes = Uint8List(16000); // 1s @ 8kHz mono s16
      // Spike in the middle
      bytes[8000] = 0xFF;
      bytes[8001] = 0x7F; // +32767
      final peaks = peaksFromPcmS16le(
        pcmBytes: bytes,
        sampleRate: 8000,
        samplesPerSecond: 10,
      );
      expect(peaks.length, 10);
      expect(peaks.any((p) => p > 0.5), isTrue);
    });

    test('isUsable is true for peaks with a known duration', () {
      final peaks = WaveformPeaks(
        peaks: Float32List.fromList([0.1, 0.9]),
        durationMs: 2000,
        samplesPerSecond: 1,
      );
      expect(peaks.isUsable, isTrue);
    });

    test('isUsable is false when the source reported no duration', () {
      // What the native generator hands back for a container whose track
      // format carries no duration key.
      final peaks = WaveformPeaks(
        peaks: Float32List.fromList([0.1, 0.9]),
        durationMs: 0,
        samplesPerSecond: 1,
      );
      expect(peaks.isUsable, isFalse);
    });

    test('isUsable is false without samples or a sample rate', () {
      expect(WaveformPeaks.empty.isUsable, isFalse);
      expect(
        WaveformPeaks(
          peaks: Float32List.fromList([0.1]),
          durationMs: 1000,
          samplesPerSecond: 0,
        ).isUsable,
        isFalse,
      );
    });

    test('sliceWaveformPeaks respects trim window', () {
      final source = WaveformPeaks(
        peaks: Float32List.fromList([0.1, 0.2, 0.9, 0.8, 0.1]),
        durationMs: 5000,
        samplesPerSecond: 1,
      );
      final sliced = sliceWaveformPeaks(
        source: source,
        trimStartMs: 2000,
        trimEndMs: 4000,
      );
      expect(sliced, isNotEmpty);
      expect(sliced.first, greaterThanOrEqualTo(0.8));
    });

    test('resamplePeaks max-pools to target length', () {
      final peaks = Float32List.fromList([0.1, 0.9, 0.2, 0.8]);
      final out = resamplePeaks(peaks, 2);
      expect(out.length, 2);
      expect(out[0], closeTo(0.9, 0.001));
      expect(out[1], closeTo(0.8, 0.001));
    });
  });
}
