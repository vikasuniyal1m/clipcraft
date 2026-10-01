import 'package:flutter_starter_kit/features/export/models/export_settings.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_render_mapper.dart';
import 'package:flutter_starter_kit/features/export/utils/visual_effect_export_mapper.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/preview_look.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Visual effect export', () {
    test('blur and glass map to preview sigma', () {
      expect(
        mapPreviewLookBlurSigma(const PreviewLook(visualEffect: 'blur')),
        kPreviewBlurGlassSigma,
      );
      expect(
        mapPreviewLookBlurSigma(const PreviewLook(visualEffect: 'glass')),
        kPreviewBlurGlassSigma,
      );
      expect(mapPreviewLookBlurSigma(const PreviewLook()), isNull);
    });

    test('PVE blur intensity matches native sigma scale', () {
      final blur = mapPreviewLookToPveBlur(
        const PreviewLook(visualEffect: 'blur'),
      );
      expect(blur, closeTo(kPreviewBlurGlassSigma / 2.5, 0.001));
    });

    test('FFmpeg filter chain includes gblur when effect active', () {
      final withBlur = buildFfmpegScalePadBlurFilter(
        width: 1080,
        height: 1920,
        look: const PreviewLook(visualEffect: 'glass'),
      );
      expect(withBlur, contains('gblur=sigma=2.40'));

      final plain = buildFfmpegScalePadBlurFilter(
        width: 1080,
        height: 1920,
        look: const PreviewLook(),
      );
      expect(plain, isNot(contains('gblur')));
    });

    test('shake and vibrate are preview-only; flash/noise/rgb export', () {
      expect(isPreviewOnlyVisualEffect('shake'), isTrue);
      expect(isPreviewOnlyVisualEffect('vibrate'), isTrue);
      expect(isPreviewOnlyVisualEffect('blur'), isFalse);
      expect(isPreviewOnlyVisualEffect('flash'), isFalse);
      expect(isPreviewOnlyVisualEffect('noise'), isFalse);
      expect(isPreviewOnlyVisualEffect('rgb'), isFalse);
      expect(isPreviewOnlyVisualEffect('zoom'), isFalse);
      expect(isPreviewOnlyVisualEffect('distortion'), isFalse);
      expect(isPreviewOnlyVisualEffect('light'), isFalse);
      expect(isPreviewOnlyVisualEffect(null), isFalse);
    });

    test('FFmpeg chains new effects', () {
      expect(
        ffmpegVisualEffectFilterSuffix(
          const PreviewLook(visualEffect: 'flash'),
        ),
        contains('eq=brightness'),
      );
      expect(
        ffmpegVisualEffectFilterSuffix(
          const PreviewLook(visualEffect: 'noise'),
        ),
        contains('noise='),
      );
      expect(
        ffmpegVisualEffectFilterSuffix(
          const PreviewLook(visualEffect: 'rgb'),
        ),
        contains('colorchannelmixer'),
      );
      expect(
        ffmpegVisualEffectFilterSuffix(
          const PreviewLook(visualEffect: 'zoom'),
        ),
        contains('scale='),
      );
      expect(
        ffmpegVisualEffectFilterSuffix(
          const PreviewLook(visualEffect: 'distortion'),
        ),
        contains('lenscorrection'),
      );
      expect(
        ffmpegVisualEffectFilterSuffix(
          const PreviewLook(visualEffect: 'light'),
        ),
        contains('eq='),
      );
    });

    test('buildPveRenderData attaches blur for blur effect', () async {
      final project = EditorProject(
        id: 'blur',
        name: 'Blur',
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
        look: const PreviewLook(visualEffect: 'blur'),
      );

      final data = await buildPveRenderData(
        project: project,
        settings: const ExportSettings(),
      );
      expect(data.blur, closeTo(kPreviewBlurGlassSigma / 2.5, 0.001));
    });

    test('buildPveRenderData omits blur without effect', () async {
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
      expect(data.blur, isNull);
    });
    test('panel opens on the first category tab', () {
      // EditorEffectsPanel seeds its selected tab from the first category, so
      // this is what the user sees before touching anything.
      expect(visualEffectCategories.first, 'Basic');
    });

    test('every category tab has effects behind it', () {
      for (final category in visualEffectCategories) {
        expect(
          visualEffectCatalog.where((e) => e.category == category),
          isNotEmpty,
          reason: 'empty tab: $category',
        );
      }
    });

    test('no effect hides in a category with no tab', () {
      final tabs = visualEffectCategories.toSet();
      for (final effect in visualEffectCatalog) {
        expect(
          tabs.contains(effect.category),
          isTrue,
          reason: '${effect.id} is in "${effect.category}", which has no tab',
        );
      }
    });

    test('catalog keeps the effects the exporter maps', () {
      final ids = visualEffectCatalog.map((e) => e.id).toSet();
      for (final id in [
        'flash',
        'noise',
        'rgb',
        'zoom',
        'distortion',
        'light',
        'blur',
        'glitch',
        'shake',
      ]) {
        expect(ids.contains(id), isTrue, reason: 'missing $id');
      }
    });

    test('effect ids are unique', () {
      final ids = visualEffectCatalog.map((e) => e.id).toList();
      expect(ids.length, ids.toSet().length);
    });
  });
}
