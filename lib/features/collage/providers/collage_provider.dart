// Riverpod state for the single active collage editing session.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../photo/models/doodle_stroke.dart';
import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../data/collage_draft_repository.dart';
import '../../photo/ml/image_labeling_processor.dart';
import '../../photo/ml/object_detection_processor.dart';
import '../../photo/utils/auto_enhance.dart';
import '../ml/cell_caption_suggester.dart';
import '../ml/face_center_processor.dart';
import '../models/collage_layout.dart';
import '../models/collage_project.dart';
import '../utils/collage_exporter.dart' show computeFaceCenterTransform;
import '../utils/content_order_suggester.dart';
import '../utils/layout_suggester.dart';

final collageProvider = NotifierProvider<CollageNotifier, CollageProject?>(
  CollageNotifier.new,
);

/// True while auto face-centering is running for some cell.
final collageFaceCenterBusyProvider = StateProvider<bool>((ref) => false);

/// One-off status message from the last auto face-centering attempt (e.g.
/// "No face detected") — shown as a SnackBar and cleared after.
final collageFaceCenterMessageProvider = StateProvider<String?>((ref) => null);

/// True while [CollageNotifier.suggestLayout] is decoding photo aspect
/// ratios.
final collageLayoutSuggestBusyProvider = StateProvider<bool>((ref) => false);

/// True while [CollageNotifier.suggestContentOrder] is labeling photos.
final collageOrderSuggestBusyProvider = StateProvider<bool>((ref) => false);

/// True while [CollageNotifier.harmonizeColors] is sampling photos.
final collageHarmonizeBusyProvider = StateProvider<bool>((ref) => false);

/// True while [CollageNotifier.addSmartCaptions] is running OCR/labeling.
final collageCaptionBusyProvider = StateProvider<bool>((ref) => false);

/// Same resumable-draft pattern as the photo editor — see
/// photo_editor_provider.dart's matching pair.
final collageDraftRepositoryProvider = Provider<CollageDraftRepository>(
  (ref) => CollageDraftRepository(),
);

/// Id of the draft file the current session is autosaving over, if any.
final activeCollageDraftIdProvider = StateProvider<String?>((ref) => null);

class CollageNotifier extends Notifier<CollageProject?> {
  @override
  CollageProject? build() => null;

  void start(CollageLayout layout) {
    state = CollageProject.empty(layout);
  }

  /// Loads a saved draft back into the editor — same spot [start] sets a
  /// fresh empty session, just with the loaded project instead.
  void resume(CollageProject project) {
    state = project.withClampedPositions();
  }

  void clear() {
    state = null;
  }

  void setImageAt(int index, String path) {
    final current = state;
    if (current == null) return;
    state = current.withImageAt(index, path);
  }

  /// Clears a cell back to empty — the Delete action on a selected cell.
  void removeImageAt(int index) {
    final current = state;
    if (current == null) return;
    state = current.withImageRemovedAt(index);
  }

  /// Adds one more photo from the editor's own Gallery tool — fills the
  /// first empty cell if there is one, otherwise grows the layout by one
  /// cell (same cell count the entry picker caps at: up to 20) and places
  /// it there. Returns false (and changes nothing) once already full at 20
  /// cells with every cell occupied, so the caller can tell the user why.
  bool addImage(String path) {
    final current = state;
    if (current == null) return false;

    final emptyIndex = current.imagePaths.indexOf(null);
    if (emptyIndex != -1) {
      state = current.withImageAt(emptyIndex, path);
      return true;
    }

    final nextCount = current.layout.cellCount + 1;
    if (nextCount > 20) return false;
    final nextLayout = kCollageLayouts.firstWhere(
      (l) => l.cellCount == nextCount,
    );
    final grown = current.withLayout(nextLayout);
    state = grown.withImageAt(current.layout.cellCount, path);
    return true;
  }

  void setTransformAt(int index, CollageCellTransform transform) {
    final current = state;
    if (current == null) return;
    state = current.withTransformAt(index, transform);
  }

  void rotateCell(int index) {
    final current = state;
    if (current == null) return;
    final rotated = current.transforms[index].rotatedClockwise();
    state = current.withTransformAt(index, rotated);
  }

  void flipCellH(int index) {
    final current = state;
    if (current == null) return;
    final t = current.transforms[index];
    state = current.withTransformAt(index, t.copyWith(flipH: !t.flipH));
  }

  void flipCellV(int index) {
    final current = state;
    if (current == null) return;
    final t = current.transforms[index];
    state = current.withTransformAt(index, t.copyWith(flipV: !t.flipV));
  }

  /// Detects the largest face in cell [index]'s photo and sets that cell's
  /// pan/zoom so the face sits centered, instead of leaving it to whatever
  /// the default cover-fit crop happened to keep. Resets rotation to 0
  /// first — the centering math only accounts for an unrotated cell.
  Future<void> autoCenterFace(int index) async {
    final current = state;
    if (current == null) return;
    final path = current.imagePaths[index];
    if (path == null) return;
    if (ref.read(collageFaceCenterBusyProvider)) return;
    ref.read(collageFaceCenterBusyProvider.notifier).state = true;
    try {
      final face = await FaceCenterProcessor.detectLargestFace(path);
      if (state?.imagePaths[index] != path) return;
      final cell = current.layout.cells[index];
      final cellAspect = (cell.width / cell.height) * current.canvasRatio;
      final transform = computeFaceCenterTransform(
        imageWidth: face.imageWidth.toDouble(),
        imageHeight: face.imageHeight.toDouble(),
        faceCenterX: face.centerX,
        faceCenterY: face.centerY,
        cellAspect: cellAspect <= 0 ? 1.0 : cellAspect,
      );
      state = state?.withTransformAt(index, transform);
    } on NoFaceDetectedException {
      ref.read(collageFaceCenterMessageProvider.notifier).state =
          'No face detected in this photo.';
    } finally {
      ref.read(collageFaceCenterBusyProvider.notifier).state = false;
    }
  }

  void swapCells(int a, int b) {
    final current = state;
    if (current == null) return;
    state = current.swapCells(a, b);
  }

  /// Scores every same-cell-count layout against the aspect ratios of the
  /// photos actually placed and switches to whichever fits best — e.g. a
  /// landscape photo ends up in a wide cell instead of needing a manual
  /// swap. No-ops (returns false) if nothing scored higher than what's
  /// already selected, or if no photos are placed yet.
  Future<bool> suggestLayout() async {
    final current = state;
    if (current == null) return false;
    if (ref.read(collageLayoutSuggestBusyProvider)) return false;
    ref.read(collageLayoutSuggestBusyProvider.notifier).state = true;
    try {
      final aspects = <double?>[];
      for (final path in current.imagePaths) {
        if (path == null) {
          aspects.add(null);
          continue;
        }
        // Header-only read: no full pixel decode just to get the aspect ratio.
        ui.ImmutableBuffer? buffer;
        ui.ImageDescriptor? descriptor;
        try {
          buffer = await ui.ImmutableBuffer.fromFilePath(path);
          descriptor = await ui.ImageDescriptor.encoded(buffer);
          aspects.add(descriptor.width / descriptor.height);
        } catch (_) {
          aspects.add(null);
        } finally {
          descriptor?.dispose();
          buffer?.dispose();
        }
      }
      if (state?.layout.id != current.layout.id) return false;

      final subjectCounts = <int?>[];
      for (final path in current.imagePaths) {
        subjectCounts.add(
          path == null ? null : await ObjectDetectionProcessor.detectObjectCount(path),
        );
      }
      if (state?.layout.id != current.layout.id) return false;

      final candidates = kCollageLayouts
          .where((l) => l.cellCount == current.layout.cellCount)
          .toList(growable: false);
      final best = suggestBestLayout(
        candidates: candidates,
        photoAspects: aspects,
        canvasRatio: current.canvasRatio,
        subjectCounts: subjectCounts,
      );
      if (best == null || best.id == current.layout.id) return false;
      state = state?.withLayout(best);
      return true;
    } finally {
      ref.read(collageLayoutSuggestBusyProvider.notifier).state = false;
    }
  }

  /// Labels every placed photo (ML Kit image labeling) and reorders cells
  /// so content-similar photos sit next to each other — a greedy
  /// nearest-neighbor chain over label-set similarity, not an optimal
  /// grouping, but enough to visibly cluster e.g. beach shots together
  /// instead of leaving them scattered in whatever order they were added.
  /// Returns false (no-op) if fewer than 2 photos are placed, or if
  /// nothing changed.
  Future<bool> suggestContentOrder() async {
    final current = state;
    if (current == null) return false;
    final filledCount = current.imagePaths.where((p) => p != null).length;
    if (filledCount < 2) return false;
    if (ref.read(collageOrderSuggestBusyProvider)) return false;
    ref.read(collageOrderSuggestBusyProvider.notifier).state = true;
    try {
      final labelSets = <Set<String>?>[];
      for (final path in current.imagePaths) {
        labelSets.add(
          path == null ? null : await ImageLabelingProcessor.labelSet(path),
        );
      }
      if (state?.layout.id != current.layout.id ||
          state?.imagePaths.length != current.imagePaths.length) {
        return false;
      }
      final order = computeContentOrder(labelSets);
      final isIdentity = order.asMap().entries.every((e) => e.key == e.value);
      if (isIdentity) return false;
      state = state?.withReordered(order);
      return true;
    } finally {
      ref.read(collageOrderSuggestBusyProvider.notifier).state = false;
    }
  }

  /// Samples every placed photo (same pixel-statistics heuristic as the
  /// Photo editor's Auto Enhance, run once per photo and averaged) and
  /// applies ONE whole-grid brightness/contrast/saturation adjustment
  /// tuned to the combined set — the single global filter can't correct
  /// one outlier photo independently of the others, but it does pull the
  /// collage's overall look toward a consistent, well-balanced default
  /// instead of whatever each photo's own exposure happened to be.
  /// Returns false if fewer than 2 photos are placed, or the result is a
  /// no-op.
  Future<bool> harmonizeColors() async {
    final current = state;
    if (current == null) return false;
    final paths = current.imagePaths.whereType<String>().toList();
    if (paths.length < 2) return false;
    if (ref.read(collageHarmonizeBusyProvider)) return false;
    ref.read(collageHarmonizeBusyProvider.notifier).state = true;
    try {
      var sumBrightness = 0.0;
      var sumContrast = 0.0;
      var sumSaturation = 0.0;
      var samples = 0;
      for (final path in paths) {
        try {
          final bytes = await File(path).readAsBytes();
          final codec = await ui.instantiateImageCodec(bytes);
          final frame = await codec.getNextFrame();
          final adjustments = await computeAutoEnhance(frame.image);
          frame.image.dispose();
          sumBrightness += adjustments.brightness;
          sumContrast += adjustments.contrast;
          sumSaturation += adjustments.saturation;
          samples++;
        } catch (_) {
          // One unreadable photo shouldn't abort the whole suggestion —
          // it's just excluded from the average.
        }
      }
      if (samples == 0) return false;
      if (state?.layout.id != current.layout.id) return false;

      final adjustments = AutoEnhanceAdjustments(
        brightness: sumBrightness / samples,
        contrast: sumContrast / samples,
        saturation: sumSaturation / samples,
      );
      if (adjustments.isNoOp) return false;
      state = state?.withFilter(
        current.filter.copyWith(
          brightness: adjustments.brightness,
          contrast: adjustments.contrast,
          saturation: adjustments.saturation,
        ),
      );
      return true;
    } finally {
      ref.read(collageHarmonizeBusyProvider.notifier).state = false;
    }
  }

  /// Suggests a one-line caption per placed photo (OCR text if the photo
  /// has any, else an image-labeling fallback like "A photo of dog") and
  /// drops each one in as its own text layer centered over that cell.
  /// Returns how many captions were added.
  Future<int> addSmartCaptions() async {
    final current = state;
    if (current == null) return 0;
    if (ref.read(collageCaptionBusyProvider)) return 0;
    ref.read(collageCaptionBusyProvider.notifier).state = true;
    try {
      final newLayers = <TextLayer>[];
      for (var i = 0; i < current.imagePaths.length; i++) {
        final path = current.imagePaths[i];
        if (path == null) continue;
        final caption = await suggestCellCaption(path);
        if (caption == null || caption.isEmpty) continue;
        final cell = current.layout.cells[i];
        final x = (cell.x + cell.width / 2) * 2 - 1;
        final y = (cell.y + cell.height / 2) * 2 - 1;
        newLayers.add(
          TextLayer(
            id: TextLayer.newId(),
            text: caption,
            timelineStartMs: 0,
            x: x.clamp(-1.0, 1.0),
            y: y.clamp(-1.0, 1.0),
          ),
        );
      }
      if (newLayers.isEmpty) return 0;
      if (state?.layout.id != current.layout.id) return 0;
      var updated = state!;
      for (final layer in newLayers) {
        updated = updated.withAddedText(layer);
      }
      state = updated;
      return newLayers.length;
    } finally {
      ref.read(collageCaptionBusyProvider.notifier).state = false;
    }
  }

  void setLayout(CollageLayout layout) {
    final current = state;
    if (current == null) return;
    state = current.withLayout(layout);
  }

  void setSpacing(double value) {
    final current = state;
    if (current == null) return;
    state = current.withSpacing(value);
  }

  void setOuterSpacing(double value) {
    final current = state;
    if (current == null) return;
    state = current.withOuterSpacing(value);
  }

  void setBackgroundColor(int argb) {
    final current = state;
    if (current == null) return;
    state = current.withBackgroundColor(argb);
  }

  void setCornerRadius(double value) {
    final current = state;
    if (current == null) return;
    state = current.withCornerRadius(value);
  }

  void setCanvasRatio(double ratio) {
    final current = state;
    if (current == null) return;
    state = current.withCanvasRatio(ratio);
  }

  // Whole-collage overlay — filter/text/sticker/doodle on top of the grid,
  // same models and provider shape as PhotoEditorNotifier (see
  // photo_editor_provider.dart) so the UI code can be reused as-is.

  void updateFilter(ClipFilterState filter) {
    final current = state;
    if (current == null) return;
    state = current.withFilter(filter);
  }

  void addText(TextLayer layer) {
    final current = state;
    if (current == null) return;
    state = current.withAddedText(layer);
  }

  void updateText(TextLayer layer) {
    final current = state;
    if (current == null) return;
    state = current.withUpdatedText(layer);
  }

  void removeText(String id) {
    final current = state;
    if (current == null) return;
    state = current.withRemovedText(id);
  }

  void addOverlaySticker(StickerLayer layer) {
    final current = state;
    if (current == null) return;
    state = current.withAddedSticker(layer);
  }

  void updateOverlaySticker(StickerLayer layer) {
    final current = state;
    if (current == null) return;
    state = current.withUpdatedSticker(layer);
  }

  void removeOverlaySticker(String id) {
    final current = state;
    if (current == null) return;
    state = current.withRemovedSticker(id);
  }

  void addDoodleStroke(DoodleStroke stroke) {
    final current = state;
    if (current == null) return;
    state = current.withAddedDoodleStroke(stroke);
  }

  void appendToLastDoodleStroke(DoodlePoint point) {
    final current = state;
    if (current == null) return;
    state = current.withAppendedToLastDoodleStroke(point);
  }

  void undoLastDoodleStroke() {
    final current = state;
    if (current == null) return;
    state = current.withoutLastDoodleStroke();
  }

  void clearDoodle() {
    final current = state;
    if (current == null) return;
    state = current.withClearedDoodle();
  }
}
