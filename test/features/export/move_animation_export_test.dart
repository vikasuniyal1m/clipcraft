import 'package:flutter_starter_kit/features/export/utils/move_animation_export.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('animated drawtext position', () {
    test('no animation keeps the old static percent expression', () {
      final pos = buildAnimatedDrawtextPosition(
        baseXPercent: 50,
        baseYPercent: 20,
        baseFontSize: 24,
        inAnimation: 'none',
        inAnimationDurationMs: 500,
        outAnimation: 'none',
        outAnimationDurationMs: 500,
        clipLocalStartSec: 0,
        clipLocalEndSec: 3,
      );
      expect(pos.x, '50%');
      expect(pos.y, '20%');
      expect(pos.fontSizeExpr, isNull);
    });

    test('fade alone does not trigger position/size expressions', () {
      final pos = buildAnimatedDrawtextPosition(
        baseXPercent: 50,
        baseYPercent: 50,
        baseFontSize: 24,
        inAnimation: 'fade',
        inAnimationDurationMs: 400,
        outAnimation: 'fade',
        outAnimationDurationMs: 400,
        clipLocalStartSec: 0,
        clipLocalEndSec: 3,
      );
      expect(pos.x, '50%');
      expect(pos.y, '50%');
      expect(pos.fontSizeExpr, isNull);
    });

    test('slideLeft produces a time-varying x expression', () {
      final pos = buildAnimatedDrawtextPosition(
        baseXPercent: 50,
        baseYPercent: 50,
        baseFontSize: 24,
        inAnimation: 'slideLeft',
        inAnimationDurationMs: 500,
        outAnimation: 'none',
        outAnimationDurationMs: 500,
        clipLocalStartSec: 1,
        clipLocalEndSec: 4,
      );
      expect(pos.x, contains('main_w-text_w'));
      expect(pos.x, contains('t-1.000'));
      // y has no slide offset applied, but once position animates both axes
      // switch to expression form together (still evaluates to the same
      // resting value — just not simplified back to the `NN%` shorthand).
      expect(pos.y, contains('main_h-text_h'));
      expect(pos.y, contains('50.00+0'));
    });

    test('zoom produces a time-varying fontsize expression', () {
      final pos = buildAnimatedDrawtextPosition(
        baseXPercent: 50,
        baseYPercent: 50,
        baseFontSize: 32,
        inAnimation: 'zoom',
        inAnimationDurationMs: 300,
        outAnimation: 'none',
        outAnimationDurationMs: 500,
        clipLocalStartSec: 0,
        clipLocalEndSec: 2,
      );
      expect(pos.fontSizeExpr, isNotNull);
      expect(pos.fontSizeExpr, contains('32'));
      expect(pos.fontSizeExpr, contains('0.15'));
    });

    test('pop starts from a larger fraction than zoom', () {
      final pos = buildAnimatedDrawtextPosition(
        baseXPercent: 50,
        baseYPercent: 50,
        baseFontSize: 32,
        inAnimation: 'pop',
        inAnimationDurationMs: 300,
        outAnimation: 'none',
        outAnimationDurationMs: 500,
        clipLocalStartSec: 0,
        clipLocalEndSec: 2,
      );
      expect(pos.fontSizeExpr, contains('0.5'));
    });
  });
}
