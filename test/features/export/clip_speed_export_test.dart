import 'package:flutter_starter_kit/features/export/utils/clip_speed_export.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_render_mapper.dart';
import 'package:flutter_starter_kit/features/export/models/export_settings.dart';
import 'package:flutter_starter_kit/features/editor/utils/speed_curve.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('VideoClip speed', () {
    test('visibleDurationMs shrinks at 2x and grows at 0.5x', () {
      const base = VideoClip(
        id: 'c1',
        sourcePath: '/a.mp4',
        sourceDurationMs: 4000,
        trimEndMs: 4000,
      );
      expect(base.visibleDurationMs, 4000);
      expect(base.copyWith(speed: 2.0).visibleDurationMs, 2000);
      expect(base.copyWith(speed: 0.5).visibleDurationMs, 8000);
    });

    test('0.25x and 4x presets scale duration', () {
      const base = VideoClip(
        id: 'c1',
        sourcePath: '/a.mp4',
        sourceDurationMs: 4000,
        trimEndMs: 4000,
      );
      expect(base.copyWith(speed: 0.25).visibleDurationMs, 16000);
      expect(base.copyWith(speed: 4.0).visibleDurationMs, 1000);
    });

    test('speedCurve round-trips in JSON', () {
      const clip = VideoClip(
        id: 'c1',
        sourcePath: '/a.mp4',
        sourceDurationMs: 4000,
        speed: 1.5,
        speedCurve: 'montage',
        speedCurveMid: 0.9,
      );
      final restored = VideoClip.fromJson(clip.toJson());
      expect(restored.speed, 1.5);
      expect(restored.speedCurve, 'montage');
      expect(restored.speedCurveMid, 0.9);
    });

    test('montage curve shortens average visible duration vs none', () {
      const base = VideoClip(
        id: 'c1',
        sourcePath: '/a.mp4',
        sourceDurationMs: 4000,
        trimEndMs: 4000,
      );
      final montage = base.copyWith(speedCurve: 'montage');
      expect(montage.visibleDurationMs, lessThan(base.visibleDurationMs));
      expect(videoClipAverageSpeed(montage), greaterThan(1.0));
    });

    test('hero curve lengthens average visible duration vs none', () {
      const base = VideoClip(
        id: 'c1',
        sourcePath: '/a.mp4',
        sourceDurationMs: 4000,
        trimEndMs: 4000,
      );
      final hero = base.copyWith(speedCurve: 'hero');
      expect(hero.visibleDurationMs, greaterThan(base.visibleDurationMs));
      expect(videoClipAverageSpeed(hero), lessThan(1.0));
    });

    test('instant speed varies across montage', () {
      const clip = VideoClip(
        id: 'c1',
        sourcePath: '/a.mp4',
        sourceDurationMs: 4000,
        speedCurve: 'montage',
      );
      final mid = videoClipInstantSpeed(clip, 0.5);
      final edge = videoClipInstantSpeed(clip, 0.05);
      expect(mid, greaterThan(edge));
    });
  });

  group('clip speed export', () {
    test('appendVideoSpeedFilter adds setpts', () {
      expect(
        appendVideoSpeedFilter('scale=1:1', 2.0),
        'scale=1:1,setpts=PTS/2.0000',
      );
      expect(appendVideoSpeedFilter('scale=1:1', 1.0), 'scale=1:1');
    });

    test('buildAtempoChain covers extreme presets', () {
      expect(buildAtempoChain(2.0), 'atempo=2.0000');
      expect(buildAtempoChain(0.5), 'atempo=0.5000');
      expect(buildAtempoChain(1.0), 'anull');
      expect(buildAtempoChain(4.0), 'atempo=2.0,atempo=2.0000');
      expect(buildAtempoChain(0.25), 'atempo=0.5,atempo=0.5000');
    });

    test('buildPveRenderData maps average curve speed', () async {
      final project = EditorProject(
        id: 'speed',
        name: 'Speed',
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
            sourceDurationMs: 4000,
            speed: 0.5,
          ),
        ],
      );

      final data = await buildPveRenderData(
        project: project,
        settings: const ExportSettings(),
      );
      expect(data.videoSegments!.single.playbackSpeed, 0.5);
    });
  });
}
