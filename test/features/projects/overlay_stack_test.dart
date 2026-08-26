import 'package:flutter_starter_kit/features/projects/models/overlay_stack.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('seedOverlayStack', () {
    test('places PIP under text under stickers', () {
      expect(
        seedOverlayStack(
          pipIds: ['pip'],
          textIds: ['text'],
          stickerIds: ['sticker'],
        ),
        ['pip', 'text', 'sticker'],
      );
    });
  });

  group('applyOverlayOrder', () {
    test('reorders multiple stickers', () {
      const stack = ['s1', 's2', 's3'];
      expect(
        applyOverlayOrder(
          stack: stack,
          id: 's1',
          op: OverlayOrderOp.bringToFront,
        ),
        ['s2', 's3', 's1'],
      );
      expect(
        applyOverlayOrder(
          stack: stack,
          id: 's3',
          op: OverlayOrderOp.sendToBack,
        ),
        ['s3', 's1', 's2'],
      );
      expect(
        applyOverlayOrder(
          stack: stack,
          id: 's1',
          op: OverlayOrderOp.bringForward,
        ),
        ['s2', 's1', 's3'],
      );
      expect(
        applyOverlayOrder(
          stack: stack,
          id: 's3',
          op: OverlayOrderOp.sendBackward,
        ),
        ['s1', 's3', 's2'],
      );
    });

    test('moves a sticker above and below text on the shared stack', () {
      const stack = ['text', 'sticker'];
      expect(
        applyOverlayOrder(
          stack: stack,
          id: 'sticker',
          op: OverlayOrderOp.sendToBack,
        ),
        ['sticker', 'text'],
      );
      expect(
        applyOverlayOrder(
          stack: ['sticker', 'text'],
          id: 'sticker',
          op: OverlayOrderOp.bringToFront,
        ),
        ['text', 'sticker'],
      );
    });

    test('keeps PIP at the back unless the sticker is sent behind it', () {
      const stack = ['pip', 'text', 'sticker'];
      expect(
        applyOverlayOrder(
          stack: stack,
          id: 'sticker',
          op: OverlayOrderOp.sendToBack,
        ),
        ['sticker', 'pip', 'text'],
      );
      expect(
        applyOverlayOrder(
          stack: stack,
          id: 'sticker',
          op: OverlayOrderOp.sendBackward,
        ),
        ['pip', 'sticker', 'text'],
      );
    });

    test('swaps overlapping layers one step at a time', () {
      const stack = ['back', 'mid', 'front'];
      final forward = applyOverlayOrder(
        stack: stack,
        id: 'mid',
        op: OverlayOrderOp.bringForward,
      );
      expect(forward, ['back', 'front', 'mid']);
      expect(forward.last, 'mid');
    });
  });

  group('reconcileOverlayStack', () {
    test('seeds missing order from text then stickers', () {
      expect(
        reconcileOverlayStack(
          stored: const [],
          textIds: const ['t1'],
          stickerIds: const ['s1', 's2'],
        ),
        ['t1', 's1', 's2'],
      );
    });
  });
}
