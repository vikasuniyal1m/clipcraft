import 'package:flutter_starter_kit/features/export/models/export_settings.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_audio_mix_mapper.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_render_mapper.dart';
import 'package:flutter_starter_kit/features/projects/models/audio_track.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PVE audio mix mapper', () {
    test('skips muted and zero-volume tracks', () async {
      expect(
        await mapAudioTrackToVideoAudioTrack(
          const AudioTrack(
            id: 'a1',
            sourcePath: r'D:\tmp\music.mp3',
            sourceDurationMs: 5000,
            muted: true,
          ),
        ),
        isNull,
      );
      expect(
        await mapAudioTrackToVideoAudioTrack(
          const AudioTrack(
            id: 'a2',
            sourcePath: r'D:\tmp\music.mp3',
            sourceDurationMs: 5000,
            volume: 0,
          ),
        ),
        isNull,
      );
    });

    test('maps trim + timeline placement + volume', () async {
      final mapped = await mapAudioTrackToVideoAudioTrack(
        const AudioTrack(
          id: 'a1',
          sourcePath: r'D:\tmp\music.mp3',
          sourceDurationMs: 10000,
          trimStartMs: 1000,
          trimEndMs: 5000,
          timelineStartMs: 2000,
          volume: 0.6,
        ),
      );
      expect(mapped, isNotNull);
      expect(mapped!.path, r'D:\tmp\music.mp3');
      expect(mapped.volume, 0.6);
      expect(mapped.audioStartTime, const Duration(milliseconds: 1000));
      expect(mapped.audioEndTime, const Duration(milliseconds: 5000));
      expect(mapped.startTime, const Duration(milliseconds: 2000));
      expect(mapped.endTime, const Duration(milliseconds: 6000));
      expect(mapped.loop, isFalse);
    });

    test('loop flag is forwarded on direct map', () async {
      final mapped = await mapAudioTrackToVideoAudioTrack(
        const AudioTrack(
          id: 'a1',
          sourcePath: r'D:\tmp\music.mp3',
          sourceDurationMs: 2000,
          loop: true,
        ),
        videoEndMs: 8000,
      );
      expect(mapped, isNotNull);
      expect(mapped!.loop, isTrue);
      expect(mapped.endTime, const Duration(milliseconds: 8000));
    });

    test('original mute disables enableAudio and zeros segment volume', () async {
      final project = EditorProject(
        id: 'mute',
        name: 'Mute',
        canvas: const ProjectCanvas(
          preset: CanvasPreset.fit,
          width: 1080,
          height: 1920,
        ),
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
        videoClips: const [
          VideoClip(
            id: 'c1',
            sourcePath: r'D:\tmp\a.mp4',
            sourceDurationMs: 3000,
          ),
        ],
        originalAudioMuted: true,
        audioTracks: const [
          AudioTrack(
            id: 'm1',
            sourcePath: r'D:\tmp\bgm.mp3',
            sourceDurationMs: 8000,
            timelineStartMs: 0,
            volume: 0.8,
          ),
        ],
      );

      expect(pveEnableOriginalAudio(project), isFalse);
      expect(pveOriginalSegmentVolume(project), 0.0);

      final data = await buildPveRenderData(
        project: project,
        settings: const ExportSettings(),
      );
      final clips = data.videoSegments ?? data.composition!.layers.first.clips;
      expect(data.enableAudio, isFalse);
      expect(clips.single.volume, 0.0);
      expect(data.audioTracks, hasLength(1));
      expect(data.audioTracks.first.volume, 0.8);
    });

    test('default project keeps original audio and empty audioTracks', () async {
      final project = EditorProject(
        id: 'plain',
        name: 'Plain',
        canvas: const ProjectCanvas(
          preset: CanvasPreset.fit,
          width: 1080,
          height: 1920,
        ),
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
        videoClips: const [
          VideoClip(
            id: 'c1',
            sourcePath: r'D:\tmp\a.mp4',
            sourceDurationMs: 3000,
          ),
        ],
      );

      final data = await buildPveRenderData(
        project: project,
        settings: const ExportSettings(),
      );
      final clips = data.videoSegments ?? data.composition!.layers.first.clips;
      expect(data.enableAudio, isTrue);
      expect(clips.single.volume, isNull);
      expect(data.audioTracks, isEmpty);
    });
  });
}
