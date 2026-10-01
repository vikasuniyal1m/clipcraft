import 'package:flutter_starter_kit/features/export/utils/audio_track_bake.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_audio_mix_mapper.dart';
import 'package:flutter_starter_kit/features/projects/models/audio_track.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('audio track bake for PVE', () {
    test('needs bake for speed or fade only', () {
      const base = AudioTrack(
        id: 'a1',
        sourcePath: r'D:\tmp\m.mp3',
        sourceDurationMs: 5000,
      );
      expect(audioTrackNeedsPveBake(base), isFalse);
      expect(audioTrackNeedsPveBake(base.copyWith(speed: 1.5)), isTrue);
      expect(audioTrackNeedsPveBake(base.copyWith(fadeInMs: 400)), isTrue);
      expect(audioTrackNeedsPveBake(base.copyWith(fadeOutMs: 300)), isTrue);
      expect(audioTrackNeedsPveBake(base.copyWith(muted: true, speed: 2)), isFalse);
      expect(audioTrackNeedsPveBake(base.copyWith(denoise: true)), isTrue);
      expect(audioTrackNeedsPveBake(base.copyWith(pitchSemitones: 4)), isTrue);
      expect(audioTrackNeedsPveBake(base.copyWith(bassBoost: 0.5)), isTrue);
      expect(
        audioTrackNeedsPveBake(
          base.copyWith(loop: true),
          duckWindows: const [(startMs: 5000, endMs: 6500)],
          videoEndMs: 8000,
        ),
        isTrue,
      );
      // Echo has pitchSemitones: 0 — only voiceEffect should trigger bake.
      expect(
        audioTrackNeedsPveBake(base.copyWith(voiceEffect: 'echo')),
        isTrue,
      );
    });

    test('voice-changer presets bake their FFmpeg fragment', () {
      const base = AudioTrack(
        id: 'a1',
        sourcePath: r'D:\tmp\m.mp3',
        sourceDurationMs: 5000,
      );
      final robot = buildAudioTrackBakeFilter(
        base.copyWith(voiceEffect: 'robot'),
      );
      expect(robot, contains('tremolo='));

      final echo = buildAudioTrackBakeFilter(
        base.copyWith(voiceEffect: 'echo'),
      );
      expect(echo, contains('aecho='));

      final plain = buildAudioTrackBakeFilter(base);
      expect(plain, isNot(contains('tremolo=')));
      expect(plain, isNot(contains('aecho=')));
    });

    test('bake filter includes atempo and afade', () {
      final filter = buildAudioTrackBakeFilter(
        const AudioTrack(
          id: 'a1',
          sourcePath: r'D:\tmp\m.mp3',
          sourceDurationMs: 8000,
          trimEndMs: 8000,
          speed: 2.0,
          fadeInMs: 500,
          fadeOutMs: 1000,
        ),
      );
      expect(filter, isNotNull);
      expect(filter, contains('atempo='));
      expect(filter, contains('afade=t=in'));
      expect(filter, contains('afade=t=out'));
      // 2x of 8000ms source → 4000ms visible; fade-out starts at 3.0s
      expect(filter, contains('st=3.000'));
    });

    test('duck is applied after loop so later cycles still dip', () {
      final filter = buildAudioTrackBakeFilter(
        const AudioTrack(
          id: 'm',
          sourcePath: r'D:\tmp\m.mp3',
          sourceDurationMs: 2000,
          trimEndMs: 2000,
          loop: true,
          lane: 0,
        ),
        videoEndMs: 8000,
        duckWindows: const [(startMs: 1000, endMs: 2500)],
      );
      expect(filter, isNotNull);
      expect(filter, contains('aloop='));
      expect(filter, contains("volume='if("));
      expect(
        filter!.indexOf('aloop='),
        lessThan(filter.indexOf("volume='if(")),
      );
    });

    test('bake filter includes denoise pitch and bass', () {
      final filter = buildAudioTrackBakeFilter(
        const AudioTrack(
          id: 'a1',
          sourcePath: r'D:\tmp\m.mp3',
          sourceDurationMs: 4000,
          denoise: true,
          pitchSemitones: 3,
          bassBoost: 0.6,
        ),
      );
      expect(filter, contains('highpass=f=200'));
      expect(filter, contains('afftdn=nr=12'));
      expect(filter, contains('asetrate='));
      expect(filter, contains('bass=g='));
    });

    test('direct map keeps trim when no bake needed', () async {
      final mapped = await mapAudioTrackToVideoAudioTrack(
        const AudioTrack(
          id: 'a1',
          sourcePath: r'D:\tmp\m.mp3',
          sourceDurationMs: 5000,
          trimStartMs: 500,
          trimEndMs: 3500,
          timelineStartMs: 1000,
          volume: 0.7,
        ),
      );
      expect(mapped, isNotNull);
      expect(mapped!.audioStartTime, const Duration(milliseconds: 500));
      expect(mapped.audioEndTime, const Duration(milliseconds: 3500));
      expect(mapped.startTime, const Duration(milliseconds: 1000));
      expect(mapped.endTime, const Duration(milliseconds: 4000));
      expect(mapped.volume, 0.7);
    });
  });
}
