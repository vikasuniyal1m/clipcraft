import 'package:flutter_starter_kit/features/editor/utils/auto_color_grade.dart';
import 'package:flutter_starter_kit/features/export/utils/watermark_export.dart';
import 'package:flutter_starter_kit/features/photo/utils/auto_enhance.dart';
import 'package:flutter_starter_kit/features/projects/models/clip_filter_state.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Auto Color Grade', () {
    test('fixed presets produce non-identity grades', () {
      expect(AutoColorGradePreset.cinematic.fixedGrade!.isIdentity, isFalse);
      expect(AutoColorGradePreset.vibrant.fixedGrade!.saturation, greaterThan(0));
      expect(AutoColorGradePreset.cool.fixedGrade!.temperature, lessThan(0));
      expect(AutoColorGradePreset.auto.fixedGrade, isNull);
    });

    test('maps AutoEnhance into ClipFilterState', () {
      const adj = AutoEnhanceAdjustments(
        brightness: 0.1,
        contrast: 0.15,
        saturation: 0.2,
      );
      final filter = clipFilterFromAutoEnhance(adj);
      expect(filter.brightness, 0.1);
      expect(filter.contrast, 0.15);
      expect(filter.saturation, 0.2);
    });

    test('resolveAutoColorGrade keeps filter id for fixed presets', () async {
      const clip = VideoClip(
        id: 'c1',
        sourcePath: '/missing.mp4',
        sourceDurationMs: 3000,
        filter: ClipFilterState(filterId: 'warm', intensity: 0.7),
      );
      final grade = await resolveAutoColorGrade(
        clip: clip,
        preset: AutoColorGradePreset.cinematic,
      );
      expect(grade.filterId, 'warm');
      expect(grade.intensity, 0.7);
      expect(grade.vignette, greaterThan(0));
    });
  });

  group('Watermark export', () {
    test('builds drawtext when enabled', () {
      final fx = ffmpegWatermarkFilter(enabled: true, text: 'ClipCraft');
      expect(fx, isNotNull);
      expect(fx, contains("drawtext=text='ClipCraft'"));
      expect(fx, contains('x=w-tw-28'));
    });

    test('returns null when disabled', () {
      expect(
        ffmpegWatermarkFilter(enabled: false, text: 'ClipCraft'),
        isNull,
      );
    });

    test('escapes special characters', () {
      expect(escapeDrawtext(r"a:b%c'd"), contains(r'\:'));
    });
  });
}
