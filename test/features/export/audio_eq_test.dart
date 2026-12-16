import 'package:flutter_starter_kit/features/export/utils/audio_fx.dart';
import 'package:flutter_starter_kit/features/export/utils/audio_track_bake.dart';
import 'package:flutter_starter_kit/features/projects/models/audio_track.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('per-track EQ + loudness', () {
    const base = AudioTrack(
      id: 'a1',
      sourcePath: r'D:\tmp\m.mp3',
      sourceDurationMs: 5000,
    );

    test('mid / treble / loudness need bake + preview FX', () {
      expect(audioTrackNeedsPveBake(base.copyWith(midBoost: 0.4)), isTrue);
      expect(audioTrackNeedsPveBake(base.copyWith(trebleBoost: 0.5)), isTrue);
      expect(
        audioTrackNeedsPveBake(base.copyWith(loudnessNormalize: true)),
        isTrue,
      );
      expect(audioTrackNeedsPreviewFx(base.copyWith(midBoost: 0.3)), isTrue);
      expect(
        audioTrackNeedsPreviewFx(base.copyWith(loudnessNormalize: true)),
        isTrue,
      );
    });

    test('audioFxFilterParts includes EQ filters', () {
      final parts = audioFxFilterParts(
        base.copyWith(midBoost: 0.5, trebleBoost: 0.4, bassBoost: 0.3),
      );
      final joined = parts.join(',');
      expect(joined, contains('bass=g='));
      expect(joined, contains('equalizer=f=1000'));
      expect(joined, contains('treble=g='));
    });

    test('loudness skips dynaudnorm when Voice Enhance is on', () {
      final withEnhance = audioFxFilterParts(
        base.copyWith(voiceEnhance: true, loudnessNormalize: true),
      );
      expect(withEnhance.join(','), contains('dynaudnorm='));
      expect(
        withEnhance.where((p) => p == 'dynaudnorm=f=150:g=12').length,
        0,
      );

      final loudOnly = audioFxFilterParts(
        base.copyWith(loudnessNormalize: true),
      );
      expect(loudOnly, contains('dynaudnorm=f=150:g=12'));
    });

    test('bake filter includes mid and treble', () {
      final filter = buildAudioTrackBakeFilter(
        base.copyWith(midBoost: 0.6, trebleBoost: 0.7),
      );
      expect(filter, contains('equalizer=f=1000'));
      expect(filter, contains('treble=g='));
    });
  });
}
