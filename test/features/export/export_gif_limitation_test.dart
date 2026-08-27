import 'dart:io';

import 'package:flutter_starter_kit/core/api/api_result.dart';
import 'package:flutter_starter_kit/features/export/data/ffmpeg_export_repository.dart';
import 'package:flutter_starter_kit/features/export/models/export_settings.dart';
import 'package:flutter_starter_kit/features/export/utils/sticker_overlay_export.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/sticker_layer.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('sticker overlay export helpers', () {
    test('mediaOverlayStickers keeps GIF and image, skips emoji', () {
      const gif = StickerLayer(
        id: 'g1',
        stickerId: 'gif',
        timelineStartMs: 0,
        durationMs: 2000,
        sourcePath: 'https://example.com/a.gif',
        isAnimated: true,
      );
      const image = StickerLayer(
        id: 'i1',
        stickerId: 'img',
        timelineStartMs: 0,
        durationMs: 2000,
        sourcePath: r'D:\tmp\sticker.png',
        isAnimated: false,
      );
      const emoji = StickerLayer(
        id: 'e1',
        stickerId: 'emoji',
        timelineStartMs: 0,
        durationMs: 2000,
        glyph: '🔥',
      );

      final media = mediaOverlayStickers([gif, image, emoji]);
      expect(media, hasLength(2));
      expect(media.map((l) => l.id), ['g1', 'i1']);
      expect(stickerNeedsMediaOverlay(gif), isTrue);
      expect(stickerNeedsMediaOverlay(emoji), isFalse);
    });

    test('buildStickerOverlayFilterComplex scales and enables by time', () {
      const layer = StickerLayer(
        id: 'g1',
        stickerId: 'gif',
        timelineStartMs: 1000,
        durationMs: 2000,
        sourcePath: r'D:\tmp\a.gif',
        isAnimated: true,
        scale: 1.0,
        opacity: 0.8,
      );
      final graph = buildStickerOverlayFilterComplex(
        inputs: const [
          StickerOverlayInput(layer: layer, localPath: r'D:\tmp\a.gif'),
        ],
        outputWidth: 1080,
        outputHeight: 1920,
      );
      expect(graph, isNotNull);
      expect(graph!.outputLabel, 'vout');
      expect(graph.filterComplex, contains('overlay='));
      expect(graph.filterComplex, contains('between(t,1.000,3.000)'));
      expect(graph.filterComplex, contains('colorchannelmixer=aa=0.800'));
      expect(graph.filterComplex, contains('setpts=PTS-STARTPTS+1.000/TB'));
    });

    test('resolveStickerMediaPath returns existing local files', () async {
      final dir = await Directory.systemTemp.createTemp('sticker_ov_');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}${Platform.pathSeparator}local.gif');
      await file.writeAsBytes([0x47, 0x49, 0x46]); // GIF header bytes
      final resolved = await resolveStickerMediaPath(
        sourcePath: file.path,
        workDir: dir,
      );
      expect(resolved, file.path);
    });
  });

  group('FfmpegExportRepository GIF export', () {
    test('no longer hard-fails on animated GIF stickers', () async {
      final repo = FfmpegExportRepository();
      final project = EditorProject(
        id: 'test_gif_export',
        name: 'Test GIF Export',
        canvas: const ProjectCanvas(
          preset: CanvasPreset.fit,
          width: 1080,
          height: 1920,
        ),
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
        videoClips: const [
          VideoClip(
            id: 'clip1',
            sourcePath: '/nonexistent.mp4',
            sourceDurationMs: 5000,
          ),
        ],
        stickerLayers: const [
          StickerLayer(
            id: 'gif1',
            stickerId: 'gif_cat',
            timelineStartMs: 0,
            durationMs: 3000,
            sourcePath: 'https://example.com/cat.gif',
            isAnimated: true,
          ),
        ],
      );

      final result = await repo.exportProject(
        project: project,
        settings: const ExportSettings(),
      );

      expect(result, isA<Failure>());
      final failure = result as Failure;
      expect(failure.code, isNot('GIF_EXPORT_NOT_SUPPORTED'));
    });
  });
}
