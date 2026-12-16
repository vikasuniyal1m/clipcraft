// Riverpod state for the single active collage editing session.

import 'dart:async' show unawaited;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ai/llm_repository.dart';
import '../../../core/api/api_result.dart';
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
import '../models/collage_theme_catalog.dart';
import '../utils/collage_exporter.dart'
    show computeCollageCellAspect, computeSmartCellTransform;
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
  final List<CollageProject> _undoStack = [];
  final List<CollageProject> _redoStack = [];
  static const int _maxHistory = 40;

  @override
  CollageProject? build() => null;

  bool get canUndo => _undoStack.isNotEmpty;

  bool get canRedo => _redoStack.isNotEmpty;

  void _clearHistory() {
    _undoStack.clear();
    _redoStack.clear();
  }

  void _commit(CollageProject next, {bool record = true}) {
    final current = state;
    if (record && current != null) {
      _undoStack.add(current);
      if (_undoStack.length > _maxHistory) _undoStack.removeAt(0);
      _redoStack.clear();
    }
    state = next;
  }

  void undo() {
    final current = state;
    if (current == null || _undoStack.isEmpty) return;
    _redoStack.add(current);
    state = _undoStack.removeLast();
  }

  void redo() {
    final current = state;
    if (_redoStack.isEmpty) return;
    if (current != null) _undoStack.add(current);
    state = _redoStack.removeLast();
  }

  void start(CollageLayout layout) {
    _clearHistory();
    state = CollageProject.empty(layout);
  }

  /// Loads a saved draft back into the editor — same spot [start] sets a
  /// fresh empty session, just with the loaded project instead.
  void resume(CollageProject project) {
    _clearHistory();
    state = project.withClampedPositions();
  }

  void clear() {
    _clearHistory();
    state = null;
  }

  void setImageAt(int index, String path) {
    final current = state;
    if (current == null) return;
    _commit(current.withImageAt(index, path));
    unawaited(autoFrameCell(index));
  }

  /// Removes the photo at [index], automatically switches to a matching layout
  /// for the remaining photo count (recorded as a single undoable step), and
  /// re-runs smart face-priority framing on unadjusted remaining cells.
  void removeImageAt(int index) {
    final current = state;
    if (current == null) return;
    _commit(current.withImageRemovedAt(index));
    unawaited(autoFrameAllCells());
  }

  /// Adds one more photo from the editor's own Gallery tool — fills the
  /// first empty cell if there is one, otherwise grows the layout by one
  /// cell (up to 20) and places it there, recorded as a single undoable step.
  /// Returns false (and changes nothing) once already full at 20 cells.
  bool addImage(String path) {
    final current = state;
    if (current == null) return false;

    final emptyIndex = current.imagePaths.indexOf(null);
    if (emptyIndex != -1) {
      _commit(current.withImageAt(emptyIndex, path));
      unawaited(autoFrameCell(emptyIndex));
      return true;
    }

    final nextCount = current.layout.cellCount + 1;
    if (nextCount > 20) return false;
    final nextLayout = defaultCollageLayoutForCount(nextCount);
    final grown = current.withLayout(nextLayout);
    _commit(grown.withImageAt(current.layout.cellCount, path));
    unawaited(autoFrameAllCells());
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
    final rotated = current.transforms[index]
        .rotatedClockwise()
        .copyWith(userAdjusted: true);
    state = current.withTransformAt(index, rotated);
  }

  void flipCellH(int index) {
    final current = state;
    if (current == null) return;
    final t = current.transforms[index];
    state = current.withTransformAt(
      index,
      t.copyWith(flipH: !t.flipH, userAdjusted: true),
    );
  }

  void flipCellV(int index) {
    final current = state;
    if (current == null) return;
    final t = current.transforms[index];
    state = current.withTransformAt(
      index,
      t.copyWith(flipV: !t.flipV, userAdjusted: true),
    );
  }

  /// Computes smart face/subject-priority framing for cell [index].
  ///
  /// Skips the cell when `transform.userAdjusted` is true unless [force] is
  /// set (e.g. explicit Auto-Fit / Reset tap). Guards against stale async
  /// completions if the user starts manually gesturing or replaces the photo
  /// while detection is in flight.
  Future<void> autoFrameCell(int index, {bool force = false}) async {
    final initial = state;
    if (initial == null || index < 0 || index >= initial.imagePaths.length) {
      return;
    }
    final path = initial.imagePaths[index];
    if (path == null) return;
    if (!force && initial.transforms[index].userAdjusted) return;

    final subject = await FaceCenterProcessor.detectBestSubject(path);
    if (subject == null) return;

    final latest = state;
    if (latest == null ||
        index < 0 ||
        index >= latest.imagePaths.length ||
        latest.imagePaths[index] != path) {
      return;
    }
    if (!force && latest.transforms[index].userAdjusted) return;

    final cellAspect = computeCollageCellAspect(latest, index);
    final transform = computeSmartCellTransform(
      imageWidth: subject.imageWidth.toDouble(),
      imageHeight: subject.imageHeight.toDouble(),
      cellAspect: cellAspect,
      faceCenterX: subject.centerX,
      faceCenterY: subject.centerY,
      faceWidth: subject.faceWidth,
      faceHeight: subject.faceHeight,
      hasFace: subject.hasFace,
    );
    state = latest.withTransformAt(index, transform);
  }

  /// Recomputes smart face-priority framing across all placed cells whose
  /// framing has not been manually overridden by the user (or all cells when
  /// [force] is true).
  Future<void> autoFrameAllCells({bool force = false}) async {
    final current = state;
    if (current == null) return;
    final futures = <Future<void>>[];
    for (var i = 0; i < current.imagePaths.length; i++) {
      if (current.imagePaths[i] == null) continue;
      if (!force && current.transforms[i].userAdjusted) continue;
      futures.add(autoFrameCell(i, force: force));
    }
    if (futures.isNotEmpty) {
      await Future.wait(futures);
    }
  }

  /// Resets cell [index] back to automatic face/subject-priority framing,
  /// clearing any manual override and rotation/flip.
  Future<void> autoCenterFace(int index) async {
    final current = state;
    if (current == null || index < 0 || index >= current.imagePaths.length) {
      return;
    }
    final path = current.imagePaths[index];
    if (path == null) return;
    if (ref.read(collageFaceCenterBusyProvider)) return;
    ref.read(collageFaceCenterBusyProvider.notifier).state = true;
    try {
      final subject = await FaceCenterProcessor.detectBestSubject(path);
      final latest = state;
      if (subject == null ||
          latest == null ||
          index >= latest.imagePaths.length ||
          latest.imagePaths[index] != path) {
        return;
      }
      final cellAspect = computeCollageCellAspect(latest, index);
      final transform = computeSmartCellTransform(
        imageWidth: subject.imageWidth.toDouble(),
        imageHeight: subject.imageHeight.toDouble(),
        cellAspect: cellAspect,
        faceCenterX: subject.centerX,
        faceCenterY: subject.centerY,
        faceWidth: subject.faceWidth,
        faceHeight: subject.faceHeight,
        hasFace: subject.hasFace,
      );
      state = latest.withTransformAt(index, transform);
      ref.read(collageFaceCenterMessageProvider.notifier).state =
          subject.hasFace
              ? 'Face auto-framed.'
              : 'Auto-framed to subject (no face detected).';
    } finally {
      ref.read(collageFaceCenterBusyProvider.notifier).state = false;
    }
  }

  void swapCells(int a, int b) {
    final current = state;
    if (current == null) return;
    state = current.swapCells(a, b);
    unawaited(autoFrameCell(a));
    unawaited(autoFrameCell(b));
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

      final candidates = collageLayoutsForCount(current.layout.cellCount);
      final best = suggestBestLayout(
        candidates: candidates,
        photoAspects: aspects,
        canvasRatio: current.canvasRatio,
        subjectCounts: subjectCounts,
      );
      if (best == null || best.id == current.layout.id) return false;
      state = state?.withLayout(best);
      unawaited(autoFrameAllCells());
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
      unawaited(autoFrameAllCells());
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
  /// Per-cell exposure match — auto-enhances each photo into its own
  /// [CollageProject.cellFilters] so mixed lighting looks closer together.
  /// Returns false if fewer than 2 photos are placed, or nothing changed.
  Future<bool> harmonizeColors() async {
    final current = state;
    if (current == null) return false;
    final paths = current.imagePaths.whereType<String>().toList();
    if (paths.length < 2) return false;
    if (ref.read(collageHarmonizeBusyProvider)) return false;
    ref.read(collageHarmonizeBusyProvider.notifier).state = true;
    try {
      final nextFilters = List<ClipFilterState>.generate(
        current.imagePaths.length,
        (i) => current.cellFilterAt(i),
      );
      var changed = false;
      for (var i = 0; i < current.imagePaths.length; i++) {
        final path = current.imagePaths[i];
        if (path == null) continue;
        try {
          final bytes = await File(path).readAsBytes();
          final codec = await ui.instantiateImageCodec(bytes);
          final frame = await codec.getNextFrame();
          final adjustments = await computeAutoEnhance(frame.image);
          frame.image.dispose();
          if (adjustments.isNoOp) continue;
          nextFilters[i] = current.cellFilterAt(i).copyWith(
                brightness: adjustments.brightness,
                contrast: adjustments.contrast,
                saturation: adjustments.saturation,
              );
          changed = true;
        } catch (_) {
          // Skip unreadable cells.
        }
      }
      if (!changed) return false;
      if (state?.layout.id != current.layout.id) return false;
      var updated = current;
      for (var i = 0; i < nextFilters.length; i++) {
        updated = updated.withCellFilterAt(i, nextFilters[i]);
      }
      _commit(updated);
      return true;
    } finally {
      ref.read(collageHarmonizeBusyProvider.notifier).state = false;
    }
  }

  /// Builds a high-contrast, non-overlapping collage caption [TextLayer] with
  /// pill backing, subtle stroke, and drop shadow so text stays crisp over
  /// both bright white and dark photo regions.
  static TextLayer buildCollageCaptionLayer({
    required String text,
    double x = 0.0,
    double y = 0.78,
    int fontSize = 20,
  }) {
    return TextLayer(
      id: TextLayer.newId(),
      text: text,
      timelineStartMs: 0,
      x: x,
      y: y,
      fontSize: fontSize,
      bold: true,
      color: '#FFFFFFFF',
      backgroundColor: '#CC000000',
      strokeColor: '#B3000000',
      strokeWidth: 1,
      shadowEnabled: true,
      shadowColor: '#CC000000',
      shadowOpacity: 0.75,
      shadowBlur: 6,
      alignment: 'center',
      isCaption: true,
    );
  }

  /// Generates a single clean, non-overlapping collage caption from all placed
  /// photos (filtering out watermarks like "Meta AI" and noisy body-part tags).
  /// Uses cloud LLM synthesis when configured and online, with an instant
  /// curated offline fallback. Replaces any prior auto-generated caption in
  /// one undoable step. Returns 1 when added, else 0.
  Future<int> addSmartCaptions() async {
    final current = state;
    if (current == null) return 0;
    final paths = current.imagePaths.whereType<String>().toList();
    if (paths.isEmpty) return 0;
    if (ref.read(collageCaptionBusyProvider)) return 0;
    ref.read(collageCaptionBusyProvider.notifier).state = true;
    try {
      final hints = await collectCollageVisionHints(paths);
      var caption = buildNaturalCollageCaption(
        hints.labels,
        ocrSnippets: hints.ocrSnippets,
      );

      final llm = LlmRepository();
      if (llm.isConfigured &&
          (hints.labels.isNotEmpty || hints.ocrSnippets.isNotEmpty)) {
        final llmHints = [
          ...hints.ocrSnippets.take(2),
          ...hints.labels.take(5),
        ];
        final llmResult = await llm.generateStoryFromPhotos(
          photoHints: llmHints,
        );
        if (llmResult case Success(:final data)) {
          final candidate = cleanCaptionText(
            data.hook.isNotEmpty ? data.hook : data.title,
          );
          if (candidate.isNotEmpty && !isNoisyWatermarkOrUiText(candidate)) {
            caption = candidate;
          }
        }
      }

      if (caption.trim().isEmpty) return 0;
      final latest = state;
      if (latest == null || latest.layout.id != current.layout.id) return 0;

      var updated = latest;
      for (final existing in updated.textLayers) {
        if (existing.isCaption) {
          updated = updated.withRemovedText(existing.id);
        }
      }
      updated = updated.withAddedText(buildCollageCaptionLayer(text: caption));
      _commit(updated);
      return 1;
    } finally {
      ref.read(collageCaptionBusyProvider.notifier).state = false;
    }
  }

  /// Removes every smart-caption text layer from the collage (recorded on undo
  /// stack) while keeping manually-added text layers intact.
  int clearCaptions() {
    final current = state;
    if (current == null) return 0;
    final captionIds = [
      for (final layer in current.textLayers)
        if (layer.isCaption) layer.id,
    ];
    if (captionIds.isEmpty) return 0;
    var updated = current;
    for (final id in captionIds) {
      updated = updated.withRemovedText(id);
    }
    _commit(updated);
    return captionIds.length;
  }

  /// LLM story overlay from sanitized photo labels (hook + title + hashtags),
  /// styled with high-contrast backing and tagged `isCaption: true` so Clear
  /// Captions and Undo/Redo manage them cleanly without overlapping duplicates.
  Future<Result<String>> addStoryFromPhotos() async {
    final current = state;
    if (current == null) {
      return const Failure(
        message: 'Open a collage first.',
        code: 'COLLAGE_EMPTY',
      );
    }
    if (ref.read(collageCaptionBusyProvider)) {
      return const Failure(
        message: 'Story is already generating.',
        code: 'COLLAGE_BUSY',
      );
    }
    ref.read(collageCaptionBusyProvider.notifier).state = true;
    try {
      final paths = current.imagePaths.whereType<String>().toList();
      final collected = await collectCollageVisionHints(paths);
      final hints = <String>[
        ...collected.ocrSnippets.take(2),
        ...collected.labels.take(6),
      ];
      if (hints.isEmpty) hints.add('captured moments');

      final result =
          await LlmRepository().generateStoryFromPhotos(photoHints: hints);
      switch (result) {
        case Failure(:final message, :final code):
          return Failure(message: message, code: code);
        case Success(:final data):
          final hook = cleanCaptionText(
            data.hook.isNotEmpty ? data.hook : data.title,
          );
          final title = cleanCaptionText(data.title);
          final layers = <TextLayer>[
            if (hook.isNotEmpty)
              buildCollageCaptionLayer(text: hook, y: -0.74, fontSize: 24),
            if (title.isNotEmpty && title != hook)
              buildCollageCaptionLayer(text: title, y: 0.56, fontSize: 18),
            if (data.hashtags.isNotEmpty)
              buildCollageCaptionLayer(
                text: data.hashtags.take(5).join(' '),
                y: 0.80,
                fontSize: 13,
              ),
          ];
          if (layers.isEmpty) return Success(data.clipboardText);
          if (state?.layout.id != current.layout.id) {
            return const Failure(
              message: 'Collage changed while writing story. Try again.',
              code: 'COLLAGE_STALE',
            );
          }
          var updated = state!;
          for (final existing in updated.textLayers) {
            if (existing.isCaption) {
              updated = updated.withRemovedText(existing.id);
            }
          }
          for (final layer in layers) {
            updated = updated.withAddedText(layer);
          }
          _commit(updated);
          return Success(data.clipboardText);
      }
    } finally {
      ref.read(collageCaptionBusyProvider.notifier).state = false;
    }
  }

  void setLayout(CollageLayout layout) {
    final current = state;
    if (current == null) return;
    state = current.withLayout(layout);
    unawaited(autoFrameAllCells());
  }

  void setSpacing(double value) {
    final current = state;
    if (current == null) return;
    // Live slider — no per-tick undo (themes / filters use _commit).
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
    _commit(current.withBackgroundColor(argb));
  }

  void setCornerRadius(double value) {
    final current = state;
    if (current == null) return;
    state = current.withCornerRadius(value);
  }

  void setCanvasRatio(double ratio) {
    final current = state;
    if (current == null) return;
    _commit(current.withCanvasRatio(ratio));
    unawaited(autoFrameAllCells());
  }

  /// Applies a curated [CollageThemeSpec] look (spacing / bg / corners / filter).
  void applyTheme(CollageThemeSpec theme) {
    final current = state;
    if (current == null) return;
    _commit(
      current
          .withSpacing(theme.spacing)
          .withOuterSpacing(theme.outerSpacing)
          .withBackgroundColor(theme.backgroundColor)
          .withCornerRadius(theme.cornerRadius)
          .withCanvasRatio(theme.canvasRatio)
          .withFilter(theme.filterState),
    );
    unawaited(autoFrameAllCells());
  }

  // Whole-collage overlay — filter/text/sticker/doodle on top of the grid,
  // same models and provider shape as PhotoEditorNotifier (see
  // photo_editor_provider.dart) so the UI code can be reused as-is.

  void updateFilter(ClipFilterState filter) {
    final current = state;
    if (current == null) return;
    _commit(current.withFilter(filter));
  }

  /// Applies a color filter to a single cell (selected cell in the UI).
  void updateCellFilter(int index, ClipFilterState filter) {
    final current = state;
    if (current == null) return;
    _commit(current.withCellFilterAt(index, filter));
  }

  void addText(TextLayer layer) {
    final current = state;
    if (current == null) return;
    _commit(current.withAddedText(layer));
  }

  void updateText(TextLayer layer) {
    final current = state;
    if (current == null) return;
    _commit(current.withUpdatedText(layer));
  }

  void removeText(String id) {
    final current = state;
    if (current == null) return;
    _commit(current.withRemovedText(id));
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
