import 'package:flutter_starter_kit/features/export/models/export_settings.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_color_filter_mapper.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_render_mapper.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/clip_filter_state.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/preview_look.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PVE color filters', () {
    test('identity look produces no color filters', () {
      expect(
        mapPreviewLookToColorFilters(const PreviewLook()),
        isEmpty,
      );
      expect(previewLookHasColorGrade(const PreviewLook()), isFalse);
    });

    test('warm filter preset produces a color filter', () {
      const look = PreviewLook(
        filterPreset: 'Warm',
        filterIntensity: 1.0,
        warmth: 0.3,
      );
      final filters = mapPreviewLookToColorFilters(look);
      expect(filters, hasLength(1));
      expect(filters.first.matrix, hasLength(20));
      expect(isIdentityColorMatrix(filters.first.matrix), isFalse);
      expect(previewLookHasColorGrade(look), isTrue);
    });

    test('sepia visual effect combines with look matrix', () {
      const look = PreviewLook(
        brightness: 0.1,
        visualEffect: 'sepia',
      );
      final matrix = exportColorMatrixForLook(look);
      expect(isIdentityColorMatrix(matrix), isFalse);
      final filters = mapPreviewLookToColorFilters(look);
      expect(filters, hasLength(1));
    });

    test('buildPveRenderData attaches colorFilters when graded', () async {
      final project = EditorProject(
        id: 'grade',
        name: 'Grade',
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
            filter: ClipFilterState(
              filterId: 'vintage',
              intensity: 1,
              saturation: 0.2,
            ),
          ),
        ],
      );

      final data = await buildPveRenderData(
        project: project,
        settings: const ExportSettings(),
      );
      expect(data.colorFilters, isNotEmpty);
      expect(data.colorFilters.first.matrix, hasLength(20));
    });

    test('buildPveRenderData omits colorFilters for Original look', () async {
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
      expect(data.colorFilters, isEmpty);
    });
  });
}
