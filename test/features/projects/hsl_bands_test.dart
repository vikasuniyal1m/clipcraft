import 'package:flutter_starter_kit/features/projects/models/clip_filter_state.dart';
import 'package:flutter_starter_kit/features/projects/models/hsl_bands.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HslBandsState', () {
    test('identity is a no-op for RGB', () {
      const bands = HslBandsState.identity;
      expect(bands.isIdentity, isTrue);
      final out = bands.applyRgb(0.8, 0.2, 0.1);
      expect(out.$1, closeTo(0.8, 1e-6));
      expect(out.$2, closeTo(0.2, 1e-6));
      expect(out.$3, closeTo(0.1, 1e-6));
    });

    test('JSON round-trip preserves band adjustments', () {
      final bands = HslBandsState.identity.copyWithBand(
        HslBandId.green,
        const HslBandAdjustment(hue: 0.2, saturation: -0.3, luminance: 0.1),
      );
      final restored = HslBandsState.fromJson(bands.toJson());
      expect(restored.green.hue, closeTo(0.2, 1e-9));
      expect(restored.green.saturation, closeTo(-0.3, 1e-9));
      expect(restored.green.luminance, closeTo(0.1, 1e-9));
      expect(restored.red.isIdentity, isTrue);
    });

    test('ClipFilterState persists hslBands', () {
      final filter = ClipFilterState(
        hslBands: HslBandsState.identity.copyWithBand(
          HslBandId.blue,
          const HslBandAdjustment(saturation: 0.5),
        ),
      );
      final restored = ClipFilterState.fromJson(filter.toJson());
      expect(restored.hslBands.blue.saturation, closeTo(0.5, 1e-9));
      expect(restored.hslBands.isIdentity, isFalse);
    });

    test('cube text includes LUT header and size samples', () {
      final bands = HslBandsState.identity.copyWithBand(
        HslBandId.red,
        const HslBandAdjustment(hue: 0.4),
      );
      final cube = generateHslBandsCubeText(bands, size: 5);
      expect(cube, contains('LUT_3D_SIZE 5'));
      expect(cube, contains('TITLE "ClipCraft HSL Bands"'));
      // 5^3 = 125 RGB triples
      final lines = cube
          .trim()
          .split('\n')
          .where((l) => RegExp(r'^\d').hasMatch(l))
          .length;
      expect(lines, 125);
    });

    test('previewApproximation moves when bands are active', () {
      final bands = HslBandsState.identity.copyWithBand(
        HslBandId.orange,
        const HslBandAdjustment(hue: 0.8, saturation: -0.6),
      );
      final approx = bands.previewApproximation();
      expect(approx.$1.abs(), greaterThan(0.01));
      expect(approx.$2.abs(), greaterThan(0.01));
    });
  });
}
