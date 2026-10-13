import 'package:flutter_starter_kit/features/collage/models/collage_layout.dart';
import 'package:flutter_starter_kit/features/collage/models/collage_project.dart';
import 'package:flutter_starter_kit/features/collage/utils/collage_exporter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CollageLayout catalog', () {
    test('every layout has at least 2 cells', () {
      for (final layout in kCollageLayouts) {
        expect(layout.cellCount, greaterThanOrEqualTo(2));
      }
    });

    test('layout ids are unique', () {
      final ids = kCollageLayouts.map((l) => l.id).toSet();
      expect(ids.length, kCollageLayouts.length);
    });

    test('covers 2 through 9 cells', () {
      final counts = kCollageLayouts.map((l) => l.cellCount).toSet();
      for (var n = 2; n <= 9; n++) {
        expect(counts.contains(n), isTrue, reason: 'no layout with $n cells');
      }
    });

    test('every cell stays within the 0..1 canvas', () {
      for (final layout in kCollageLayouts) {
        for (final cell in layout.cells) {
          expect(cell.x, inInclusiveRange(0.0, 1.0));
          expect(cell.y, inInclusiveRange(0.0, 1.0));
          expect(cell.x + cell.width, lessThanOrEqualTo(1.0001));
          expect(cell.y + cell.height, lessThanOrEqualTo(1.0001));
        }
      }
    });
  });

  group('CollageProject', () {
    test('empty project has one null slot per cell', () {
      final project = CollageProject.empty(kCollageLayouts.first);
      expect(project.imagePaths.length, kCollageLayouts.first.cellCount);
      expect(project.imagePaths.every((p) => p == null), isTrue);
      expect(project.isComplete, isFalse);
    });

    test('withImageAt fills one slot and leaves others untouched', () {
      final layout = kCollageLayouts.firstWhere((l) => l.id == '2h');
      final project = CollageProject.empty(layout).withImageAt(0, '/a.jpg');
      expect(project.imagePaths[0], '/a.jpg');
      expect(project.imagePaths[1], isNull);
      expect(project.isComplete, isFalse);

      final full = project.withImageAt(1, '/b.jpg');
      expect(full.isComplete, isTrue);
    });

    test('withLayout carries over images into matching cell indices', () {
      final twoCell = kCollageLayouts.firstWhere((l) => l.id == '2h');
      final fourCell = kCollageLayouts.firstWhere((l) => l.id == '4g');
      final project = CollageProject.empty(
        twoCell,
      ).withImageAt(0, '/a.jpg').withImageAt(1, '/b.jpg');

      final switched = project.withLayout(fourCell);
      expect(switched.layout.id, '4g');
      expect(switched.imagePaths.length, 4);
      expect(switched.imagePaths[0], '/a.jpg');
      expect(switched.imagePaths[1], '/b.jpg');
      expect(switched.imagePaths[2], isNull);
      expect(switched.imagePaths[3], isNull);
    });

    test('switching to a smaller layout drops extra images', () {
      final fourCell = kCollageLayouts.firstWhere((l) => l.id == '4g');
      final twoCell = kCollageLayouts.firstWhere((l) => l.id == '2h');
      final project = CollageProject.empty(fourCell)
          .withImageAt(0, '/a.jpg')
          .withImageAt(1, '/b.jpg')
          .withImageAt(2, '/c.jpg')
          .withImageAt(3, '/d.jpg');

      final switched = project.withLayout(twoCell);
      expect(switched.imagePaths.length, 2);
      expect(switched.imagePaths, ['/a.jpg', '/b.jpg']);
    });
  });

  group('coverFitSrcRect', () {
    test('wider image crops left/right to match a square cell', () {
      final rect = coverFitSrcRect(
        imageWidth: 400,
        imageHeight: 200,
        destAspect: 1.0,
      );
      // Square crop centered in a 400x200 image → 200x200 at x=100.
      expect(rect.width, 200);
      expect(rect.height, 200);
      expect(rect.left, 100);
      expect(rect.top, 0);
    });

    test('taller image crops top/bottom to match a square cell', () {
      final rect = coverFitSrcRect(
        imageWidth: 200,
        imageHeight: 400,
        destAspect: 1.0,
      );
      expect(rect.width, 200);
      expect(rect.height, 200);
      expect(rect.left, 0);
      expect(rect.top, 100);
    });

    test('matching aspect ratio needs no crop', () {
      final rect = coverFitSrcRect(
        imageWidth: 300,
        imageHeight: 200,
        destAspect: 1.5,
      );
      expect(rect.width, 300);
      expect(rect.height, 200);
      expect(rect.left, 0);
      expect(rect.top, 0);
    });

    test('zoom shrinks the crop around the same center with no pan', () {
      final rect = coverFitSrcRect(
        imageWidth: 400,
        imageHeight: 400,
        destAspect: 1.0,
        zoom: 2.0,
      );
      expect(rect.width, 200);
      expect(rect.height, 200);
      expect(rect.left, 100);
      expect(rect.top, 100);
    });

    test('pan shifts the zoomed crop but stays inside the base rect', () {
      final base = coverFitSrcRect(
        imageWidth: 400,
        imageHeight: 400,
        destAspect: 1.0,
      );
      final panned = coverFitSrcRect(
        imageWidth: 400,
        imageHeight: 400,
        destAspect: 1.0,
        zoom: 2.0,
        panX: 1.0,
        panY: -1.0,
      );
      // zoom=2 → 200x200 window, 200px of margin per axis in a 400x400
      // base; max pan (±1) moves the window by the full margin/2 = 100px.
      expect(panned.left, 200); // pushed to the right edge.
      expect(panned.top, 0); // pushed to the top edge.
      expect(panned.width, 200);
      expect(panned.height, 200);
      // Stays fully within the base (unzoomed) rect on every side.
      expect(panned.left, greaterThanOrEqualTo(base.left));
      expect(panned.top, greaterThanOrEqualTo(base.top));
      expect(panned.right, lessThanOrEqualTo(base.right));
      expect(panned.bottom, lessThanOrEqualTo(base.bottom));
    });

    test('zoom below 1 is clamped to 1 (no-op)', () {
      final rect = coverFitSrcRect(
        imageWidth: 400,
        imageHeight: 200,
        destAspect: 1.0,
        zoom: 0.5,
      );
      expect(rect.width, 200);
      expect(rect.height, 200);
    });
  });

  group('CollageCellTransform', () {
    test('copyWith clamps scale to 1..6 but leaves pan unbounded', () {
      const base = CollageCellTransform();
      final t = base.copyWith(scale: 10, panX: 5, panY: -5);
      expect(t.scale, 6.0);
      // Pan is deliberately NOT clamped — dragging should never hit an
      // artificial wall (see the comment on CollageCellTransform.copyWith).
      expect(t.panX, 5.0);
      expect(t.panY, -5.0);
    });

    test('withImageAt resets that cell transform to identity', () {
      final layout = kCollageLayouts.firstWhere((l) => l.id == '2h');
      final zoomed = CollageProject.empty(layout)
          .withImageAt(0, '/a.jpg')
          .withTransformAt(0, const CollageCellTransform(scale: 2));
      final replaced = zoomed.withImageAt(0, '/b.jpg');
      expect(replaced.transforms[0].scale, 1.0);
    });

    test('rotatedClockwise cycles through 0/1/2/3 and wraps', () {
      var t = const CollageCellTransform();
      for (final expected in [1, 2, 3, 0]) {
        t = t.rotatedClockwise();
        expect(t.quarterTurns, expected);
      }
    });

    test('copyWith quarterTurns wraps into 0..3', () {
      final t = const CollageCellTransform().copyWith(quarterTurns: 7);
      expect(t.quarterTurns, 3);
    });
  });

  group('CollageProject swapCells', () {
    test('swaps image + transform between two cells', () {
      final layout = kCollageLayouts.firstWhere((l) => l.id == '2h');
      final project = CollageProject.empty(layout)
          .withImageAt(0, '/a.jpg')
          .withImageAt(1, '/b.jpg')
          .withTransformAt(0, const CollageCellTransform(scale: 2))
          .withTransformAt(1, const CollageCellTransform(flipH: true));

      final swapped = project.swapCells(0, 1);
      expect(swapped.imagePaths, ['/b.jpg', '/a.jpg']);
      expect(swapped.transforms[0].flipH, isTrue);
      expect(swapped.transforms[1].scale, 2.0);
    });

    test('swapping a cell with itself is a no-op', () {
      final layout = kCollageLayouts.firstWhere((l) => l.id == '2h');
      final project = CollageProject.empty(layout).withImageAt(0, '/a.jpg');
      final swapped = project.swapCells(0, 0);
      expect(swapped.imagePaths, project.imagePaths);
    });
  });

  group('CollageProject adjustments', () {
    test('withSpacing/withCornerRadius clamp to sane ranges', () {
      final layout = kCollageLayouts.first;
      final project = CollageProject.empty(layout);
      expect(project.withSpacing(999).spacing, 40.0);
      expect(project.withSpacing(-5).spacing, 0.0);
      expect(project.withCornerRadius(999).cornerRadius, 60.0);
      expect(project.withCornerRadius(-5).cornerRadius, 0.0);
    });

    test('withCanvasRatio updates the ratio', () {
      final layout = kCollageLayouts.first;
      final project = CollageProject.empty(layout).withCanvasRatio(9 / 16);
      expect(project.canvasRatio, closeTo(9 / 16, 0.0001));
    });
  });

  group('CollageCanvasRatio catalog', () {
    test('includes the common presets', () {
      final ids = kCollageCanvasRatios.map((r) => r.id).toSet();
      expect(ids, containsAll(['1x1', '9x16', '16x9', '4x5', '3x4']));
    });
  });
}
