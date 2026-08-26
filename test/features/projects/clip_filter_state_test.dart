import 'package:flutter_starter_kit/features/editor/models/filter_catalog.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_color_filter_mapper.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/clip_filter_state.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ClipFilterState', () {
    test('copyWith keeps unrelated fields independent', () {
      const base = ClipFilterState(
        brightness: 0.2,
        contrast: -0.1,
        tint: 0.4,
      );
      final next = base.copyWith(shadows: 0.5);
      expect(next.brightness, 0.2);
      expect(next.contrast, -0.1);
      expect(next.tint, 0.4);
      expect(next.shadows, 0.5);
    });

    test('reset all adjustments keeps filter id + intensity', () {
      const state = ClipFilterState(
        filterId: 'cinematic',
        intensity: 0.7,
        brightness: 0.3,
        vignette: 0.4,
      );
      final reset = ClipFilterState(
        filterId: state.filterId,
        intensity: state.intensity,
      );
      expect(reset.filterId, 'cinematic');
      expect(reset.intensity, 0.7);
      expect(reset.brightness, 0);
      expect(reset.vignette, 0);
    });

    test('VideoClip JSON round-trips filter block', () {
      const filter = ClipFilterState(
        filterId: 'warm',
        intensity: 0.8,
        brightness: 0.1,
        temperature: 0.25,
        highlights: -0.2,
        fade: 0.15,
      );
      const clip = VideoClip(
        id: 'c1',
        sourcePath: r'D:\tmp\a.mp4',
        sourceDurationMs: 3000,
        filter: filter,
      );
      final restored = VideoClip.fromJson(clip.toJson());
      expect(restored.filter, filter);
      expect(restored.tint, 0); // tint default in this sample
    });

    test('legacy tint field migrates into filter.tint', () {
      final clip = VideoClip.fromJson({
        'id': 'c2',
        'sourcePath': r'D:\tmp\b.mp4',
        'sourceDurationMs': 2000,
        'tint': 0.35,
      });
      expect(clip.filter.tint, closeTo(0.35, 0.001));
      expect(clip.tint, closeTo(0.35, 0.001));
    });

    test('mapProjectColorFilters emits timed filters per clip', () {
      final project = EditorProject(
        id: 'p1',
        name: 'Grade',
        canvas: const ProjectCanvas(
          preset: CanvasPreset.fit,
          width: 1080,
          height: 1920,
        ),
        createdAt: DateTime.utc(2026, 1, 1),
        updatedAt: DateTime.utc(2026, 1, 1),
        videoClips: [
          const VideoClip(
            id: 'c1',
            sourcePath: r'D:\tmp\a.mp4',
            sourceDurationMs: 2000,
            filter: ClipFilterState(brightness: 0.4),
          ),
          const VideoClip(
            id: 'c2',
            sourcePath: r'D:\tmp\b.mp4',
            sourceDurationMs: 2000,
            timelineStartMs: 2000,
            filter: ClipFilterState(saturation: -0.5),
          ),
        ],
      );

      final filters = mapProjectColorFilters(project);
      expect(filters.length, 2);
      expect(filters[0].startTime, Duration.zero);
      expect(filters[0].endTime, const Duration(milliseconds: 2000));
      expect(filters[1].startTime, const Duration(milliseconds: 2000));
      expect(
        filters[1].endTime,
        const Duration(milliseconds: 4000),
      );
      expect(
        isIdentityColorMatrix(exportColorMatrixForClipFilter(
          const ClipFilterState(),
        )),
        isTrue,
      );
      expect(
        FilterCatalog.presetNameForId('cinematic'),
        'Cinematic',
      );
    });
  });
}
