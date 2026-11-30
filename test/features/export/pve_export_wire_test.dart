import 'package:flutter_starter_kit/features/export/models/export_settings.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_render_mapper.dart';
import 'package:flutter_starter_kit/features/export/utils/text_layer_rasterizer.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/clip_transition.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/sticker_layer.dart';
import 'package:flutter_starter_kit/features/projects/models/text_layer.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pro_video_editor/pro_video_editor.dart' as pve;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PVE wire / mapper', () {
    test('exportEngineId is pve or ffmpeg', () {
      final id = exportEngineId();
      expect(id == 'pve' || id == 'ffmpeg', isTrue);
    });

    test('maps dissolve / fade types to PVE enums', () {
      expect(
        mapClipTransitionTypeForTest(ClipTransitionType.dissolve),
        pve.ClipTransitionType.dissolve,
      );
      expect(
        mapClipTransitionTypeForTest(ClipTransitionType.fadeToBlack),
        pve.ClipTransitionType.fadeToBlack,
      );
      expect(
        mapClipTransitionTypeForTest(ClipTransitionType.wipe),
        pve.ClipTransitionType.wipe,
      );
      expect(mapClipTransitionTypeForTest(null), isNull);
      expect(mapClipTransitionTypeForTest(ClipTransitionType.none), isNull);
    });

    test('buildPveRenderData maps trim + transition + output size', () async {
      final project = EditorProject(
        id: 'p1',
        name: 'Test',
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
            sourceDurationMs: 5000,
            trimStartMs: 500,
            trimEndMs: 3500,
            transitionType: ClipTransitionType.dissolve,
            transitionDurationMs: 600,
          ),
          VideoClip(
            id: 'c2',
            sourcePath: r'D:\tmp\b.mp4',
            sourceDurationMs: 4000,
            timelineStartMs: 3000,
          ),
        ],
      );

      final data = await buildPveRenderData(
        project: project,
        settings: const ExportSettings(resolution: ExportResolution.p1080),
        id: 'task_1',
      );

      expect(data.id, 'task_1');
      expect(data.videoSegments, isNotNull);
      expect(data.videoSegments!.length, 2);
      expect(data.videoSegments![0].startTime, const Duration(milliseconds: 500));
      expect(data.videoSegments![0].endTime, const Duration(milliseconds: 3500));
      expect(data.videoSegments![0].transition?.type,
          pve.ClipTransitionType.dissolve);
      expect(data.videoSegments![0].transition?.duration,
          const Duration(milliseconds: 600));
      expect(data.videoSegments![1].transition, isNull);
      expect(data.transform?.width, 1080);
      expect(data.transform?.height, 1920);
      expect(data.maxFrameRate, 30);
    });

    test('buildPveRenderData omits transition on single clip', () async {
      final project = EditorProject(
        id: 'p2',
        name: 'Solo',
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
            sourcePath: r'D:\tmp\solo.mp4',
            sourceDurationMs: 2000,
            transitionType: ClipTransitionType.dissolve,
          ),
        ],
      );

      final data = await buildPveRenderData(
        project: project,
        settings: const ExportSettings(),
      );
      final clips = data.videoSegments ?? data.composition!.layers.first.clips;
      expect(clips.length, 1);
      expect(clips.single.transition, isNull);
    });

    test('stickerExportLayout centers Alignment(0,0) on canvas mid', () {
      const layer = StickerLayer(
        id: 's1',
        stickerId: 'cat',
        timelineStartMs: 0,
        scale: 1,
      );
      final layout = stickerExportLayout(
        layer: layer,
        outputWidth: 1080,
        outputHeight: 1920,
      );
      const size = 1080 * 0.15;
      expect(layout.size.width, closeTo(size, 0.01));
      expect(layout.offset.dx, closeTo(1080 / 2 - size / 2, 0.01));
      expect(layout.offset.dy, closeTo(1920 / 2 - size / 2, 0.01));
      expect(layout.rotationRad, 0);
    });

    test('maps GIF sticker to looping ImageLayer', () async {
      final project = EditorProject(
        id: 'p3',
        name: 'Stickers',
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
            sourcePath: r'D:\tmp\solo.mp4',
            sourceDurationMs: 5000,
          ),
        ],
        stickerLayers: const [
          StickerLayer(
            id: 'gif1',
            stickerId: 'gif_cat',
            timelineStartMs: 500,
            durationMs: 2000,
            sourcePath: 'https://example.com/cat.gif',
            isAnimated: true,
            x: 0,
            y: 0,
            scale: 1.5,
            rotation: 90,
          ),
          StickerLayer(
            id: 'png1',
            stickerId: 'static',
            timelineStartMs: 1000,
            durationMs: 1500,
            sourcePath: r'D:\tmp\sticker.png',
            isAnimated: false,
          ),
        ],
      );

      final data = await buildPveRenderData(
        project: project,
        settings: const ExportSettings(),
      );

      expect(data.imageLayers, isNotNull);
      expect(data.imageLayers!.length, 2);

      final gif = data.imageLayers!.firstWhere((l) => l.loop);
      expect(gif.startTime, const Duration(milliseconds: 500));
      expect(gif.endTime, const Duration(milliseconds: 2500));
      expect(gif.rotation, closeTo(1.5707963267948966, 0.001));
      // 72 logical px box at scale 1.5; no preview size → 360dp-wide fallback.
      expect(gif.size!.width, closeTo(72 * (1080 / 360) * 1.5, 0.01));
      expect(
        gif.offset!.dx + gif.size!.width / 2,
        closeTo(1080 / 2, 0.01),
      );
      expect(gif.image.networkUrl, 'https://example.com/cat.gif');

      final png = data.imageLayers!.firstWhere((l) => !l.loop);
      expect(png.startTime, const Duration(milliseconds: 1000));
      expect(png.endTime, const Duration(milliseconds: 2500));
      expect(png.image.file?.path, r'D:\tmp\sticker.png');
    });

    test('mapTextLayerAnimations maps fade / slide / zoom', () {
      const layer = TextLayer(
        id: 't1',
        text: 'Hello',
        timelineStartMs: 0,
        inAnimation: 'fade',
        inAnimationDurationMs: 400,
        outAnimation: 'slideUp',
        outAnimationDurationMs: 300,
      );
      final animations = mapTextLayerAnimations(layer);
      expect(animations.length, 2);
      expect(animations[0].type, pve.LayerAnimationType.fade);
      expect(animations[0].phase, pve.AnimationPhase.animateIn);
      expect(animations[1].type, pve.LayerAnimationType.slide);
      expect(animations[1].slideDirection, pve.SlideDirection.top);
      expect(animations[1].phase, pve.AnimationPhase.animateOut);
    });

    test('mapStickerLayerAnimations maps in/out/loop', () {
      const layer = StickerLayer(
        id: 's1',
        stickerId: 'emoji_fire',
        timelineStartMs: 0,
        glyph: '🔥',
        inAnimation: 'fade',
        inAnimationDurationMs: 400,
        outAnimation: 'zoom',
        outAnimationDurationMs: 300,
        loopAnimation: 'pulse',
        loopAnimationDurationMs: 800,
      );
      final animations = mapStickerLayerAnimations(layer);
      expect(animations.length, 3);
      expect(animations[0].phase, pve.AnimationPhase.animateIn);
      expect(animations[1].phase, pve.AnimationPhase.animateOut);
      expect(animations[2].phase, pve.AnimationPhase.animateInOut);
    });

    test('rasterizeTextLayer produces a PNG', () async {
      const layer = TextLayer(
        id: 't1',
        text: 'Export me',
        timelineStartMs: 0,
        fontSize: 32,
        bold: true,
        color: '#FFFFFFFF',
      );
      final raster = await rasterizeTextLayer(
        layer: layer,
        outputWidth: 1080,
        outputHeight: 1920,
        canvasWidth: 1080,
        canvasHeight: 1920,
      );
      expect(raster, isNotNull);
      expect(raster!.pngBytes.length, greaterThan(100));
      expect(raster.pngBytes[0], 0x89); // PNG magic
      expect(raster.width, greaterThan(10));
      expect(raster.height, greaterThan(10));
    });

    test('buildPveRenderData includes rasterized text layer', () async {
      final project = EditorProject(
        id: 'p4',
        name: 'Text',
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
            sourcePath: r'D:\tmp\solo.mp4',
            sourceDurationMs: 5000,
          ),
        ],
        textLayers: const [
          TextLayer(
            id: 'txt1',
            text: 'Hello PVE',
            timelineStartMs: 200,
            durationMs: 2000,
            trimStartMs: 0,
            trimEndMs: 2000,
            x: 0,
            y: -0.5,
            fontSize: 40,
            inAnimation: 'fade',
            inAnimationDurationMs: 250,
          ),
        ],
      );

      final data = await buildPveRenderData(
        project: project,
        settings: const ExportSettings(),
      );

      expect(data.imageLayers, isNotNull);
      expect(data.imageLayers!.length, 1);
      final text = data.imageLayers!.single;
      expect(text.startTime, const Duration(milliseconds: 200));
      expect(text.endTime, const Duration(milliseconds: 2200));
      expect(text.image.byteArray, isNotNull);
      expect(text.image.byteArray!.length, greaterThan(100));
      expect(text.animations, isNotEmpty);
      expect(text.animations.first.type, pve.LayerAnimationType.fade);
    });
  });
}
