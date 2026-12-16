import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_starter_kit/core/api/api_result.dart';
import 'package:flutter_starter_kit/core/theme/app_theme.dart';
import 'package:flutter_starter_kit/features/editor/providers/editor_action_provider.dart';
import 'package:flutter_starter_kit/features/editor/utils/slow_mo_clip_bake.dart';
import 'package:flutter_starter_kit/features/editor/utils/speed_curve.dart';
import 'package:flutter_starter_kit/features/editor/widgets/editor_video_speed_panel.dart';
import 'package:flutter_starter_kit/features/export/models/export_settings.dart';
import 'package:flutter_starter_kit/features/export/utils/clip_speed_export.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_render_mapper.dart';
import 'package:flutter_starter_kit/features/projects/data/project_repository.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_starter_kit/features/projects/providers/projects_provider.dart';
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

    test('velocity presets ramp up and whip', () {
      const ramp = VideoClip(
        id: 'c1',
        sourcePath: '/a.mp4',
        sourceDurationMs: 4000,
        speedCurve: SpeedCurveId.rampUp,
      );
      expect(
        videoClipInstantSpeed(ramp, 0.9),
        greaterThan(videoClipInstantSpeed(ramp, 0.1)),
      );
      const whip = VideoClip(
        id: 'c2',
        sourcePath: '/a.mp4',
        sourceDurationMs: 4000,
        speedCurve: SpeedCurveId.whip,
      );
      expect(
        videoClipInstantSpeed(whip, 0.5),
        greaterThan(videoClipInstantSpeed(whip, 0.2)),
      );
      final setpts = ffmpegSpeedCurveSetpts(ramp);
      expect(setpts, isNotNull);
      expect(setpts, startsWith("setpts='"));
      expect(setpts, contains('if(lt(T,'));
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

  group('Smooth Slow-Mo (optical-flow interpolation)', () {
    test('VideoClip smoothSlowMo round-trips in JSON and checks speed < 1.0', () {
      const slow = VideoClip(
        id: 'c1',
        sourcePath: '/a.mp4',
        sourceDurationMs: 4000,
        speed: 0.5,
        smoothSlowMo: true,
        smoothSlowMoCachePath: '/cache/slowmo_c1.mp4',
      );
      final restored = VideoClip.fromJson(slow.toJson());
      expect(restored.smoothSlowMo, isTrue);
      expect(restored.smoothSlowMoCachePath, '/cache/slowmo_c1.mp4');
      expect(restored.isSmoothSlowMoEligible, isTrue);
      expect(restored.hasActiveSmoothSlowMo, isTrue);

      final normal = restored.copyWith(speed: 1.0);
      expect(normal.isSmoothSlowMoEligible, isFalse);
      expect(normal.hasActiveSmoothSlowMo, isFalse);
    });

    test('appendVideoSpeedFilter appends minterpolate only when smoothSlowMo & speed < 1', () {
      expect(
        appendVideoSpeedFilter('scale=1:1', 0.5, smoothSlowMo: true),
        'scale=1:1,setpts=PTS/0.5000,minterpolate=fps=60:mi_mode=mci:mc_mode=aobmc:vsbmc=1',
      );
      expect(
        appendVideoSpeedFilter('scale=1:1', 2.0, smoothSlowMo: true),
        'scale=1:1,setpts=PTS/2.0000',
      );
      expect(
        buildSmoothSlowMoFilter(targetFps: 60, highQuality: false),
        'minterpolate=fps=60:mi_mode=blend',
      );
    });

    test('projectNeedsFfmpegExport routes active Smooth Slow-Mo clips to FFmpeg', () {
      final project = EditorProject(
        id: 'slowmo-route',
        name: 'SlowMo',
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
            sourcePath: '/a.mp4',
            sourceDurationMs: 4000,
            speed: 0.5,
            smoothSlowMo: true,
          ),
        ],
      );
      expect(projectNeedsFfmpegExport(project), isTrue);
    });

    test('updateVideoClipSpeed persists smoothSlowMo and supports undo/redo', () async {
      final tempDir = await Directory.systemTemp.createTemp('clipcraft_slowmo_');
      addTearDown(() => tempDir.delete(recursive: true));

      final repo = ProjectRepository(documentsDirectory: tempDir);
      final initial = EditorProject(
        id: 'p-slowmo',
        name: 'SlowMo Undo',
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
            sourcePath: '/missing.mp4',
            sourceDurationMs: 4000,
            speed: 0.5,
          ),
        ],
      );
      await repo.saveProject(initial);

      final container = ProviderContainer(
        overrides: [projectRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      final actions = container.read(editorActionProvider.notifier);
      final ok = await actions.updateVideoClipSpeed(
        projectId: initial.id,
        clipId: 'c1',
        smoothSlowMo: true,
      );
      expect(ok, isTrue);

      var saved = await repo.getProject(initial.id);
      expect((saved as Success<EditorProject>).data.videoClips.single.smoothSlowMo, isTrue);

      await actions.undo(initial.id);
      saved = await repo.getProject(initial.id);
      expect((saved as Success<EditorProject>).data.videoClips.single.smoothSlowMo, isFalse);

      await actions.redo(initial.id);
      saved = await repo.getProject(initial.id);
      expect((saved as Success<EditorProject>).data.videoClips.single.smoothSlowMo, isTrue);
    });

    testWidgets('EditorVideoSpeedPanel shows Smooth Slow-Mo toggle only when speed < 1.0', (tester) async {
      bool? toggledValue;

      Widget wrap(VideoClip clip) => MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              body: SizedBox(
                width: 360,
                child: EditorVideoSpeedPanel(
                  clip: clip,
                  onConfirm: () {},
                  onBack: () {},
                  onChanged: ({
                    speed,
                    speedCurve,
                    speedCurveMid,
                    smoothSlowMo,
                  }) {
                    toggledValue = smoothSlowMo;
                  },
                ),
              ),
            ),
          );

      // Hidden at 1.0x
      await tester.pumpWidget(
        wrap(
          const VideoClip(
            id: 'c1',
            sourcePath: '/a.mp4',
            sourceDurationMs: 4000,
            speed: 1.0,
          ),
        ),
      );
      expect(find.text('Smooth Slow-Mo'), findsNothing);

      // Visible at 0.5x and toggles cleanly with no overflow
      await tester.pumpWidget(
        wrap(
          const VideoClip(
            id: 'c1',
            sourcePath: '/a.mp4',
            sourceDurationMs: 4000,
            speed: 0.5,
          ),
        ),
      );
      expect(find.text('Smooth Slow-Mo'), findsOneWidget);

      await tester.tap(find.byType(Switch));
      await tester.pump();
      expect(toggledValue, isTrue);
    });
  });
}
