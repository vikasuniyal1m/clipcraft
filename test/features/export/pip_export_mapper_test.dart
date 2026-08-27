import 'package:flutter_starter_kit/features/export/models/export_settings.dart';
import 'package:flutter_starter_kit/features/export/utils/pip_export_mapper.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_render_mapper.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/clip_transition.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/pip_layer.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PIP export mapper', () {
    test('pipExportLayout centers default corner Alignment on canvas', () {
      const layer = PipLayer(
        id: 'pip1',
        sourcePath: r'D:\tmp\pip.mp4',
        sourceDurationMs: 4000,
        x: 0.55,
        y: 0.55,
        scale: 1,
      );
      final layout = pipExportLayout(
        layer: layer,
        outputWidth: 1080,
        outputHeight: 1920,
      );
      final expectedW = 1080 * 0.30;
      final expectedH = expectedW * 1920 / 1080;
      expect(layout.width, closeTo(expectedW, 0.01));
      expect(layout.height, closeTo(expectedH, 0.01));
      final centerX = ((0.55 + 1) / 2) * 1080;
      final centerY = ((0.55 + 1) / 2) * 1920;
      expect(layout.offset.dx, closeTo(centerX - expectedW / 2, 0.01));
      expect(layout.offset.dy, closeTo(centerY - expectedH / 2, 0.01));
    });

    test('projectUsesPipComposition is true only with pip layers', () {
      final bare = EditorProject(
        id: 'p0',
        name: 'Bare',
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
      expect(projectUsesPipComposition(bare), isFalse);

      final withPip = bare.copyWith(
        pipLayers: const [
          PipLayer(
            id: 'pip1',
            sourcePath: r'D:\tmp\pip.mp4',
            sourceDurationMs: 2000,
            durationMs: 2000,
          ),
        ],
      );
      expect(projectUsesPipComposition(withPip), isTrue);
    });

    test('buildPveRenderData switches to composition when PIP present',
        () async {
      final project = EditorProject(
        id: 'p-pip',
        name: 'PIP',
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
            sourcePath: r'D:\tmp\main.mp4',
            sourceDurationMs: 5000,
            transitionType: ClipTransitionType.dissolve,
            transitionDurationMs: 500,
          ),
          VideoClip(
            id: 'c2',
            sourcePath: r'D:\tmp\b.mp4',
            sourceDurationMs: 4000,
            timelineStartMs: 5000,
          ),
        ],
        pipLayers: const [
          PipLayer(
            id: 'pip1',
            sourcePath: r'D:\tmp\pip.mp4',
            sourceDurationMs: 3000,
            timelineStartMs: 500,
            durationMs: 2000,
            x: 0.6,
            y: 0.6,
            scale: 1.2,
            muted: true,
          ),
        ],
      );

      final data = await buildPveRenderData(
        project: project,
        settings: const ExportSettings(resolution: ExportResolution.p1080),
        id: 'pip_export',
      );

      expect(data.videoSegments, isNull);
      expect(data.composition, isNotNull);
      expect(data.composition!.layers.length, 2);
      final main = data.composition!.layers.first;
      expect(main.clips.length, 2);
      expect(main.clips.first.transition, isNull);
      expect(main.clips.first.playbackSpeed, isNull);
      final pip = data.composition!.layers.last;
      expect(pip.clips.single.timelineStart, const Duration(milliseconds: 500));
      expect(pip.clips.single.volume, 0.0);
      expect(pip.transform?.size?.width, greaterThan(0));
    });

    test('pipVisibleAtTimeline respects start/end window', () {
      const layer = PipLayer(
        id: 'pip1',
        sourcePath: r'D:\tmp\pip.mp4',
        sourceDurationMs: 5000,
        timelineStartMs: 1000,
        durationMs: 2000,
      );
      expect(pipVisibleAtTimeline(layer: layer, timelineMs: 999), isFalse);
      expect(pipVisibleAtTimeline(layer: layer, timelineMs: 1000), isTrue);
      expect(pipVisibleAtTimeline(layer: layer, timelineMs: 2999), isTrue);
      expect(pipVisibleAtTimeline(layer: layer, timelineMs: 3000), isFalse);
    });

    test('EditorProject persists pipLayers in JSON', () {
      final project = EditorProject(
        id: 'p-json',
        name: 'JSON',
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
            sourceDurationMs: 2000,
          ),
        ],
        pipLayers: const [
          PipLayer(
            id: 'pip1',
            sourcePath: r'D:\tmp\pip.mp4',
            sourceDurationMs: 1500,
            durationMs: 1000,
          ),
        ],
      );
      final restored = EditorProject.fromJson(project.toJson());
      expect(restored.pipLayers.length, 1);
      expect(restored.pipLayers.single.id, 'pip1');
      expect(restored.knownOverlayIds, contains('pip1'));
      expect(restored.resolvedOverlayStack, contains('pip1'));
    });
    test('PipLayer JSON round-trips image/rotate/opacity/mask/crop', () {
      const layer = PipLayer(
        id: 'pip1',
        sourcePath: r'D:\tmp\photo.png',
        sourceDurationMs: 3000,
        durationMs: 3000,
        isImage: true,
        rotation: 45,
        opacity: 0.7,
        mask: PipMask.circle,
        cropInset: 0.15,
      );
      final restored = PipLayer.fromJson(layer.toJson());
      expect(restored.isImage, isTrue);
      expect(restored.rotation, 45);
      expect(restored.opacity, 0.7);
      expect(restored.mask, PipMask.circle);
      expect(restored.cropInset, closeTo(0.15, 0.001));
    });

    test('projectUsesPipComposition ignores image-only PIP', () {
      final withImage = EditorProject(
        id: 'p0',
        name: 'Img',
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
        pipLayers: const [
          PipLayer(
            id: 'pip1',
            sourcePath: r'D:\tmp\a.png',
            sourceDurationMs: 3000,
            isImage: true,
          ),
        ],
      );
      expect(projectUsesPipComposition(withImage), isFalse);
    });
  });
}
