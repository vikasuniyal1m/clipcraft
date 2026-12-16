import 'package:flutter_starter_kit/features/export/utils/motion_track_export.dart';
import 'package:flutter_starter_kit/features/projects/models/motion_track_point.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('motion track export', () {
    test('drawtext xy follows pose samples', () {
      const points = [
        MotionTrackPoint(timeMs: 1000, x: 0.0, y: 0.0),
        MotionTrackPoint(timeMs: 3000, x: 0.5, y: -0.25),
      ];
      final xy = buildMotionTrackedDrawtextXy(
        points: points,
        baseX: 0.1,
        baseY: 0.0,
        clipTimelineStartMs: 1000,
      );
      expect(xy, isNotNull);
      expect(xy!.x, contains('main_w-text_w'));
      expect(xy.y, contains('main_h-text_h'));
      expect(xy.x, contains('if(lt(t'));
    });

    test('piecewise holds first value before first sample', () {
      final expr = buildPiecewiseLinearExpr(
        timesSec: const [1.0, 2.0],
        values: const [10.0, 90.0],
      );
      expect(expr, startsWith('if(lt(t'));
      expect(expr, contains('10.00'));
      expect(expr, contains('90.00'));
    });
  });
}
