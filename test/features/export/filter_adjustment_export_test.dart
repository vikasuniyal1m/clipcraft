import 'package:flutter_starter_kit/features/editor/models/filter_catalog.dart';
import 'package:flutter_starter_kit/features/export/utils/ffmpeg_color_matrix_export.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_color_filter_mapper.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/clip_filter_state.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Filters & adjustments export integration', () {
    test('identity grade skips FFmpeg geq bake', () {
      expect(
        buildFfmpegColorMatrixFilter(exportColorMatrixForClipFilter(
          const ClipFilterState(),
        )),
        isNull,
      );
      expect(
        appendFfmpegColorMatrixFilter(
          'scale=1080:1920',
          exportColorMatrixForClipFilter(const ClipFilterState()),
        ),
        'scale=1080:1920',
      );
    });

    test('non-identity grade appends geq using preview matrix coeffs', () {
      const filter = ClipFilterState(
        filterId: 'cinematic',
        intensity: 1,
        brightness: 0.25,
        contrast: 0.1,
        saturation: -0.2,
        exposure: 0.05,
        temperature: 0.3,
        tint: -0.15,
        highlights: 0.2,
        shadows: -0.1,
        sharpen: 0.15,
        fade: 0.2,
        vignette: 0.35,
      );
      final matrix = exportColorMatrixForClipFilter(filter);
      expect(isIdentityColorMatrix(matrix), isFalse);

      final frag = buildFfmpegColorMatrixFilter(matrix);
      expect(frag, isNotNull);
      expect(frag!, contains('format=gbrp'));
      expect(frag, contains('geq=r='));
      expect(frag, contains('format=yuv420p'));

      final chained = appendFfmpegColorMatrixFilter('scale=1080:1920', matrix);
      expect(chained.startsWith('scale=1080:1920,'), isTrue);
      expect(chained, contains('geq=r='));
    });

    test('preview matrix uses filter preset name + intensity', () {
      const strong = ClipFilterState(filterId: 'warm', intensity: 1);
      const weak = ClipFilterState(filterId: 'warm', intensity: 0);
      final strongM = exportColorMatrixForClipFilter(strong);
      final weakM = exportColorMatrixForClipFilter(weak);
      expect(isIdentityColorMatrix(weakM), isTrue);
      expect(isIdentityColorMatrix(strongM), isFalse);
      expect(
        FilterCatalog.presetNameForId('warm'),
        'Warm',
      );
    });

    test('intensity 0 keeps Adjust sliders', () {
      const withAdj = ClipFilterState(
        filterId: 'warm',
        intensity: 0,
        brightness: 0.4,
      );
      expect(
        isIdentityColorMatrix(exportColorMatrixForClipFilter(withAdj)),
        isFalse,
      );
    });

    test('black and white preset is greyscale', () {
      final m = exportColorMatrixForClipFilter(
        const ClipFilterState(filterId: 'bw', intensity: 1),
      );
      expect(isIdentityColorMatrix(m), isFalse);
      // All three RGB rows match → luminance-only output.
      for (var col = 0; col < 5; col++) {
        expect(m[col], closeTo(m[5 + col], 0.001));
        expect(m[col], closeTo(m[10 + col], 0.001));
      }
    });

    test('multi-clip PVE filters keep per-clip windows and differ by grade',
        () {
      final project = EditorProject(
        id: 'export-grade',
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
              filterId: 'cinematic',
              intensity: 0.9,
              brightness: 0.2,
            ),
          ),
          VideoClip(
            id: 'c2',
            sourcePath: r'D:\tmp\b.mp4',
            sourceDurationMs: 2500,
            timelineStartMs: 3000,
            filter: ClipFilterState(
              filterId: 'vintage',
              intensity: 1,
              temperature: 0.4,
              fade: 0.25,
            ),
          ),
        ],
      );

      final filters = mapProjectColorFilters(project);
      expect(filters.length, 2);

      // Timeline windows unchanged (start/end = editor clip windows).
      expect(filters[0].startTime, Duration.zero);
      expect(filters[0].endTime, const Duration(milliseconds: 3000));
      expect(filters[1].startTime, const Duration(milliseconds: 3000));
      expect(filters[1].endTime, const Duration(milliseconds: 5500));

      expect(filters[0].matrix, isNot(equals(filters[1].matrix)));

      // Canvas size is independent of color filters.
      expect(project.canvas.width, 1080);
      expect(project.canvas.height, 1920);
    });

    test('all adjustment knobs change export matrix vs identity', () {
      const knobs = <ClipFilterState>[
        ClipFilterState(brightness: 0.4),
        ClipFilterState(contrast: 0.4),
        ClipFilterState(saturation: -0.5),
        ClipFilterState(exposure: 0.5),
        ClipFilterState(temperature: 0.5),
        ClipFilterState(tint: 0.5),
        ClipFilterState(highlights: 0.5),
        ClipFilterState(shadows: 0.5),
        ClipFilterState(sharpen: 0.5),
        ClipFilterState(fade: 0.5),
        ClipFilterState(vignette: 0.5),
      ];
      for (final filter in knobs) {
        expect(
          isIdentityColorMatrix(exportColorMatrixForClipFilter(filter)),
          isFalse,
          reason: 'expected non-identity for $filter',
        );
      }
    });
  });
}
