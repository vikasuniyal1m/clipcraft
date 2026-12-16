import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_starter_kit/features/collage/ml/cell_caption_suggester.dart';
import 'package:flutter_starter_kit/features/collage/models/collage_layout.dart';
import 'package:flutter_starter_kit/features/collage/models/collage_project.dart';
import 'package:flutter_starter_kit/features/collage/providers/collage_provider.dart';
import 'package:flutter_starter_kit/features/collage/utils/collage_exporter.dart';
import 'package:flutter_starter_kit/features/projects/models/text_layer.dart';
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

  group('computeSmartCellTransform (face-priority auto-framing)', () {
    test('centers off-center face inside narrow 5-column vertical strip without blank edge gaps', () {
      // 1080x1920 portrait photo placed in a narrow 5-column strip (aspect ~0.2).
      const imageW = 1080.0;
      const imageH = 1920.0;
      const cellAspect = 0.2;
      const faceX = 320.0; // off-center to the left
      const faceY = 540.0;

      final t = computeSmartCellTransform(
        imageWidth: imageW,
        imageHeight: imageH,
        cellAspect: cellAspect,
        faceCenterX: faceX,
        faceCenterY: faceY,
        faceWidth: 220,
        faceHeight: 260,
        hasFace: true,
      );

      expect(t.userAdjusted, isFalse);
      // Fills the narrow strip completely (coverScale / containScale = 2.8125).
      expect(t.scale, closeTo(2.8125, 0.01));

      // Verify exact preview/export parity math places the face at cell center:
      const containScale = cellAspect / imageW < 1.0 / imageH
          ? cellAspect / imageW
          : 1.0 / imageH;
      final dispScale = containScale * t.scale;
      final shiftX = t.panX * (t.scale - 1) / 2 * cellAspect;
      final renderedFaceX = (faceX - imageW / 2) * dispScale + shiftX;
      expect(renderedFaceX, closeTo(0.0, 0.001));

      // Verify photo edge never pulls inside the cell (no blank letterbox gap):
      final dispW = imageW * dispScale;
      final maxShiftX = (dispW - cellAspect) / 2;
      expect(shiftX.abs(), lessThanOrEqualTo(maxShiftX + 1e-6));
    });

    test('clamps pan to photo edge when face is at extreme corner', () {
      const imageW = 1080.0;
      const imageH = 1920.0;
      const cellAspect = 0.2;

      final t = computeSmartCellTransform(
        imageWidth: imageW,
        imageHeight: imageH,
        cellAspect: cellAspect,
        faceCenterX: 40.0,
        faceCenterY: 40.0,
        hasFace: true,
      );

      const containScale = cellAspect / imageW < 1.0 / imageH
          ? cellAspect / imageW
          : 1.0 / imageH;
      final dispW = imageW * containScale * t.scale;
      final shiftX = t.panX * (t.scale - 1) / 2 * cellAspect;
      final maxShiftX = (dispW - cellAspect) / 2;
      expect(shiftX, closeTo(maxShiftX, 1e-6));
    });

    test('frames wide horizontal strip with upper-subject fallback when no face detected', () {
      const imageW = 1080.0;
      const imageH = 1920.0;
      const cellAspect = 2.0; // wide 2-row strip

      final t = computeSmartCellTransform(
        imageWidth: imageW,
        imageHeight: imageH,
        cellAspect: cellAspect,
        hasFace: false,
      );

      expect(t.scale, greaterThan(1.0));
      // Upper subject (0.36 * height) shifts image downward (positive panY) so
      // upper subject stays centered instead of showing the bottom of the photo.
      expect(t.panY, greaterThan(0.0));
      expect(t.userAdjusted, isFalse);
    });

    test('userAdjusted flag round-trips through JSON and preserves across withLayout', () {
      const manual = CollageCellTransform(
        scale: 2.2,
        panX: 0.4,
        panY: -0.2,
        userAdjusted: true,
      );
      final roundTripped = CollageCellTransform.fromJson(manual.toJson());
      expect(roundTripped.userAdjusted, isTrue);
      expect(roundTripped.scale, closeTo(2.2, 1e-6));

      final layout2h = kCollageLayouts.firstWhere((l) => l.id == '2h');
      final layout2v = kCollageLayouts.firstWhere((l) => l.id == '2v');
      final switched = CollageProject.empty(layout2h)
          .withImageAt(0, '/a.jpg')
          .withTransformAt(0, manual)
          .withLayout(layout2v);
      expect(switched.transforms[0].userAdjusted, isTrue);
      expect(switched.transforms[0].scale, closeTo(2.2, 1e-6));

      // Replacing the image resets userAdjusted to false.
      final replaced = switched.withImageAt(0, '/b.jpg');
      expect(replaced.transforms[0].userAdjusted, isFalse);
    });
  });

  group('Dynamic frame/layout synchronization on add/delete', () {
    test('deleting an image compacts photos and switches to matching layout', () {
      final layout5 = collageLayoutsForCount(5).first;
      const manual = CollageCellTransform(
        scale: 2.0,
        panX: 0.3,
        panY: -0.2,
        userAdjusted: true,
      );
      final project = CollageProject.empty(layout5)
          .withImageAt(0, '/1.jpg')
          .withImageAt(1, '/2.jpg')
          .withImageAt(2, '/3.jpg')
          .withImageAt(3, '/4.jpg')
          .withImageAt(4, '/5.jpg')
          .withTransformAt(3, manual);

      final afterDelete = project.withImageRemovedAt(1);
      expect(afterDelete.layout.cellCount, 4);
      expect(afterDelete.imagePaths, ['/1.jpg', '/3.jpg', '/4.jpg', '/5.jpg']);
      // Preserves manual transform on shifted remaining photo ('/4.jpg' -> index 2).
      expect(afterDelete.transforms[2].userAdjusted, isTrue);
      expect(afterDelete.transforms[2].scale, closeTo(2.0, 1e-6));
    });

    test('deleting down to 1 photo uses kSingleCellCollageLayout and round-trips JSON', () {
      final layout2 = kCollageLayouts.firstWhere((l) => l.id == '2h');
      final project = CollageProject.empty(layout2)
          .withImageAt(0, '/a.jpg')
          .withImageAt(1, '/b.jpg');

      final oneLeft = project.withImageRemovedAt(0);
      expect(oneLeft.layout.id, kSingleCellCollageLayout.id);
      expect(oneLeft.layout.cellCount, 1);
      expect(oneLeft.imagePaths, ['/b.jpg']);

      final restored = CollageProject.fromJson(oneLeft.toJson());
      expect(restored.layout.id, kSingleCellCollageLayout.id);
      expect(restored.imagePaths, ['/b.jpg']);

      final zeroLeft = oneLeft.withImageRemovedAt(0);
      expect(zeroLeft.layout.id, kSingleCellCollageLayout.id);
      expect(zeroLeft.imagePaths, [null]);
    });

    test('collageLayoutsForCount covers 1, 2, 3, 4, 5..20 dynamically', () {
      for (var n = 1; n <= 20; n++) {
        final layouts = collageLayoutsForCount(n);
        expect(layouts, isNotEmpty, reason: 'missing layout for $n');
        for (final layout in layouts) {
          expect(layout.cellCount, n);
        }
      }
    });

    test('removeImageAt + undo/redo restores deleted photo and previous layout atomically', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(collageProvider.notifier);
      final layout3 = collageLayoutsForCount(3).first;
      notifier.start(layout3);
      notifier.setImageAt(0, '/a.jpg');
      notifier.setImageAt(1, '/b.jpg');
      notifier.setImageAt(2, '/c.jpg');

      notifier.removeImageAt(1);
      final afterDelete = container.read(collageProvider)!;
      expect(afterDelete.layout.cellCount, 2);
      expect(afterDelete.imagePaths, ['/a.jpg', '/c.jpg']);

      notifier.undo();
      final afterUndo = container.read(collageProvider)!;
      expect(afterUndo.layout.id, layout3.id);
      expect(afterUndo.layout.cellCount, 3);
      expect(afterUndo.imagePaths, ['/a.jpg', '/b.jpg', '/c.jpg']);

      notifier.redo();
      final afterRedo = container.read(collageProvider)!;
      expect(afterRedo.layout.cellCount, 2);
      expect(afterRedo.imagePaths, ['/a.jpg', '/c.jpg']);
    });
  });

  group('Natural collage caption generation', () {
    test('filters out Meta AI / watermarks and noisy body-part/clothing tags', () {
      final caption = buildNaturalCollageCaption(
        const ['hand', 'hair', 'jeans', 'shirt', 'room'],
        ocrSnippets: const ['Meta AI', '12:55', '91%'],
      );
      expect(caption, 'Captured Moments');
      expect(caption.toLowerCase(), isNot(contains('a photo of')));
      expect(caption.toLowerCase(), isNot(contains('meta ai')));
    });

    test('produces natural scene phrases from meaningful vision labels', () {
      expect(
        buildNaturalCollageCaption(const ['hair', 'sunset', 'beach', 'hand']),
        'Golden Hour Vibes',
      );
      expect(
        buildNaturalCollageCaption(const ['coffee', 'food']),
        'Coffee Break',
      );
    });

    test('cleanCaptionText strips raw prompt templates', () {
      expect(cleanCaptionText('A photo of Golden Sunset'), 'Golden Sunset');
      expect(cleanCaptionText('#mountain_view'), 'mountain view');
    });

    test('keeps genuine multi-word OCR quotes while dropping watermarks', () {
      final caption = buildNaturalCollageCaption(
        const ['room', 'wall'],
        ocrSnippets: const ['Meta AI', 'Best Weekend Ever'],
      );
      expect(caption, 'Best Weekend Ever');
    });

    test('sanitizeVisionLabels deduplicates and strips raw prompt prefixes', () {
      final cleaned = sanitizeVisionLabels(const [
        'A photo of jeans',
        'A photo of hand',
        'A photo of sunset',
        'Sunset',
        '#sunset',
        'beach',
        'BEACH',
        'Meta AI',
      ]);
      expect(cleaned, ['sunset', 'beach']);
      expect(isNoisyWatermarkOrUiText('Meta AI'), isTrue);
    });

    test('cleanCaptionText wraps/truncates very long captions on word boundary', () {
      final long = cleanCaptionText(
        'A photo of an unforgettable golden sunset over the peaceful mountain lake valley',
      );
      expect(long.length, lessThanOrEqualTo(48));
      expect(long.endsWith('...'), isTrue);
      expect(long.toLowerCase(), isNot(startsWith('a photo of')));
    });

    test('buildCollageCaptionLayer creates high-contrast banner and single/clear delete supports undo/redo', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(collageProvider.notifier);
      notifier.start(collageLayoutsForCount(3).first);

      final caption = CollageNotifier.buildCollageCaptionLayer(
        text: 'Golden Hour Vibes',
      );
      const manual = TextLayer(
        id: 'manual-1',
        text: 'My Custom Title',
        timelineStartMs: 0,
        isCaption: false,
      );

      // Contrast & placement checks:
      expect(caption.isCaption, isTrue);
      expect(caption.bold, isTrue);
      expect(caption.backgroundColor, '#CC000000');
      expect(caption.strokeWidth, greaterThanOrEqualTo(1));
      expect(caption.shadowEnabled, isTrue);
      expect(caption.x, 0.0);
      expect(caption.y, closeTo(0.78, 1e-6));

      notifier.addText(caption);
      notifier.addText(manual);
      expect(container.read(collageProvider)!.textLayers.length, 2);

      // Single-caption delete + undo/redo:
      notifier.removeText(caption.id);
      expect(
        container.read(collageProvider)!.textLayers.map((t) => t.id),
        ['manual-1'],
      );
      notifier.undo();
      expect(container.read(collageProvider)!.textLayers.length, 2);

      // Clear all captions removes only isCaption layers and is undoable:
      final removed = notifier.clearCaptions();
      expect(removed, 1);
      expect(
        container.read(collageProvider)!.textLayers.map((t) => t.id),
        ['manual-1'],
      );
      notifier.undo();
      expect(container.read(collageProvider)!.textLayers.length, 2);
      notifier.redo();
      expect(container.read(collageProvider)!.textLayers.length, 1);
    });

    test('computeOverlayExportCenter keeps bottom caption inside canvas bounds WYSIWYG', () {
      final center = computeOverlayExportCenter(
        x: 0.0,
        y: 0.78,
        overlayWidth: 500,
        overlayHeight: 120,
        canvasWidth: 1080,
        canvasHeight: 1920,
        alignment: 'center',
        useAlignBounds: true,
      );
      expect(center.dx, closeTo(540.0, 1e-6));
      // Bottom edge stays safely inside 1920px canvas (no bottom clipping).
      expect(center.dy + 60, lessThanOrEqualTo(1920.0));
      expect(center.dy - 60, greaterThanOrEqualTo(0.0));
    });
  });
}
