import 'package:flutter_starter_kit/features/export/utils/beauty_export.dart';
import 'package:flutter_starter_kit/features/export/utils/visual_effect_export_mapper.dart';
import 'package:flutter_starter_kit/features/projects/models/preview_look.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('beauty + effect intensity', () {
    test('beauty filter scales with amount', () {
      expect(ffmpegBeautyFilter(0), isNull);
      expect(ffmpegBeautyFilter(0.5), contains('gblur=sigma='));
      expect(ffmpegBeautyFilter(0.5), contains('eq=brightness='));
    });

    test('visual effect intensity scales blur / skips near zero', () {
      const look = PreviewLook(visualEffect: 'blur', visualEffectIntensity: 1);
      expect(ffmpegVisualEffectFilterSuffix(look), contains('gblur=sigma='));
      expect(
        ffmpegVisualEffectFilterSuffix(
          look.copyWith(visualEffectIntensity: 0),
        ),
        isNull,
      );
      final soft = ffmpegVisualEffectFilterSuffix(
        look.copyWith(visualEffectIntensity: 0.25),
      )!;
      final full = ffmpegVisualEffectFilterSuffix(look)!;
      expect(soft, isNot(equals(full)));
    });
  });
}
