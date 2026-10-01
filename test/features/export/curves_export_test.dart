import 'package:flutter_starter_kit/features/export/utils/curves_export.dart';
import 'package:flutter_starter_kit/features/projects/models/curve_point.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('curves export', () {
    test('identity curve produces no filter', () {
      expect(ffmpegCurvesFilter(kIdentityCurve), isNull);
    });

    test('non-identity curve builds a master curves filter', () {
      final filter = ffmpegCurvesFilter(const [
        CurvePoint(0, 0),
        CurvePoint(0.25, 0.15),
        CurvePoint(0.75, 0.9),
        CurvePoint(1, 1),
      ]);
      expect(filter, isNotNull);
      expect(filter, startsWith("curves=master='"));
      expect(filter, contains('0.2500/0.1500'));
      expect(filter, contains('0.7500/0.9000'));
    });

    test('duplicate/out-of-order x values are sorted and deduped', () {
      final filter = ffmpegCurvesFilter(const [
        CurvePoint(1, 1),
        CurvePoint(0.5, 0.5), // duplicate x after a 0.5/0.6 below
        CurvePoint(0.5, 0.6),
        CurvePoint(0, 0),
      ]);
      expect(filter, isNotNull);
      // Only one 0.5 entry should survive.
      final occurrences = RegExp(r'0\.5000/').allMatches(filter!).length;
      expect(occurrences, 1);
    });

    test('fewer than 2 usable points yields no filter', () {
      expect(ffmpegCurvesFilter(const [CurvePoint(0.5, 0.5)]), isNull);
    });
  });

  group('evaluateCurveAt', () {
    test('identity curve returns input unchanged', () {
      expect(evaluateCurveAt(kIdentityCurve, 0.3), closeTo(0.3, 0.0001));
    });

    test('interpolates between points', () {
      const points = [CurvePoint(0, 0), CurvePoint(1, 0.5)];
      expect(evaluateCurveAt(points, 0.5), closeTo(0.25, 0.0001));
    });

    test('clamps outside the point range', () {
      const points = [CurvePoint(0.2, 0.3), CurvePoint(0.8, 0.9)];
      expect(evaluateCurveAt(points, 0), 0.3);
      expect(evaluateCurveAt(points, 1), 0.9);
    });
  });
}
