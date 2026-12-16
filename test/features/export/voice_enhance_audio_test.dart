import 'package:flutter_starter_kit/features/export/utils/audio_fx.dart';
import 'package:flutter_starter_kit/features/export/utils/audio_track_bake.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_audio_mix_mapper.dart';
import 'package:flutter_starter_kit/features/export/utils/timeline_audio_mix.dart';
import 'package:flutter_starter_kit/features/projects/models/audio_track.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Pro Voice Enhance', () {
    test('audioFxFilterParts prefers enhance over denoise', () {
      const track = AudioTrack(
        id: 'a',
        sourcePath: '/a.m4a',
        sourceDurationMs: 1000,
        denoise: true,
        voiceEnhance: true,
      );
      final parts = audioFxFilterParts(track);
      expect(parts, contains(kVoiceEnhanceAudioFilter));
      expect(parts.join(','), isNot(contains(kDenoiseAudioFilter)));
    });

    test('originalAudioFxFilter prefers enhance', () {
      expect(
        originalAudioFxFilter(denoise: true, voiceEnhance: true),
        kVoiceEnhanceAudioFilter,
      );
      expect(
        originalAudioFxFilter(denoise: true),
        kDenoiseAudioFilter,
      );
      expect(originalAudioFxFilter(denoise: false), isNull);
    });

    test('timeline mix bakes enhance on original audio', () {
      final mix = buildTimelineAudioMix(
        tracks: const [],
        includeOriginalVideoAudio: true,
        originalVolume: 0.8,
        originalVoiceEnhance: true,
      );
      expect(mix, isNotNull);
      expect(mix!.filterComplex, contains('equalizer=f=3000'));
      expect(mix.filterComplex, contains('dynaudnorm='));
      expect(mix.filterComplex, isNot(contains('highpass=f=200,afftdn=nr=12')));
    });

    test('PVE bake needed for voiceEnhance tracks', () {
      const base = AudioTrack(
        id: 'a1',
        sourcePath: r'D:\tmp\m.mp3',
        sourceDurationMs: 5000,
      );
      expect(audioTrackNeedsPveBake(base.copyWith(voiceEnhance: true)), isTrue);
      expect(audioTrackNeedsPreviewFx(base.copyWith(voiceEnhance: true)), isTrue);
      final filter = buildAudioTrackBakeFilter(
        base.copyWith(voiceEnhance: true),
      );
      expect(filter, contains('equalizer=f=3000'));
    });

    test('projectNeedsOriginalAudioBake respects enhance flag', () {
      final project = EditorProject.create(
        id: 'p1',
        name: 't',
        canvasPreset: CanvasPreset.portrait916,
      ).copyWith(
        originalAudioVoiceEnhance: true,
        originalAudioVolume: 1,
      );
      expect(projectNeedsOriginalAudioBake(project), isTrue);
      expect(
        projectNeedsOriginalAudioBake(
          project.copyWith(originalAudioVoiceEnhance: false),
        ),
        isFalse,
      );
    });
  });
}
