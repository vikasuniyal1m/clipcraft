import 'package:flutter_starter_kit/core/api/api_result.dart';
import 'package:flutter_starter_kit/features/export/data/ffmpeg_export_repository.dart';
import 'package:flutter_starter_kit/features/export/models/export_settings.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/sticker_layer.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FfmpegExportRepository GIF limitation', () {
    test('fails with GIF_EXPORT_NOT_SUPPORTED when project has animated GIF stickers', () async {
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
      expect(failure.code, 'GIF_EXPORT_NOT_SUPPORTED');
      expect(failure.message, contains('GIF'));
      expect(failure.message, contains('animated'));
      expect(failure.message, contains('cannot preserve'));
    });

    test('proceeds past GIF check when project has no animated GIF stickers', () async {
      final repo = FfmpegExportRepository();
      final project = EditorProject(
        id: 'test_no_gif',
        name: 'Test No GIF',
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
            id: 'sticker1',
            stickerId: 'static_sticker',
            timelineStartMs: 0,
            durationMs: 3000,
            sourcePath: 'https://example.com/sticker.png',
            isAnimated: false,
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

    test('passes GIF check when stickerLayers is empty', () async {
      final repo = FfmpegExportRepository();
      final project = EditorProject(
        id: 'test_empty_stickers',
        name: 'Test Empty Stickers',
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
