// Riverpod state for the single active freestyle-collage editing session.

import 'dart:ui' as ui;
import 'dart:ui' show BlendMode;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../photo/models/doodle_stroke.dart';
import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../../photo/ml/selfie_cutout_processor.dart';
import '../data/freestyle_draft_repository.dart';
import '../models/collage_theme_catalog.dart';
import '../models/freestyle_project.dart';

/// True while freestyle ML background removal is running.
final freestyleMlCutoutBusyProvider = StateProvider<bool>((ref) => false);

final freestyleProvider =
    NotifierProvider<FreestyleNotifier, FreestyleProject?>(
      FreestyleNotifier.new,
    );

/// Same resumable-draft pattern as the photo editor and grid collage.
final freestyleDraftRepositoryProvider = Provider<FreestyleDraftRepository>(
  (ref) => FreestyleDraftRepository(),
);

/// Id of the draft file the current session is autosaving over, if any.
final activeFreestyleDraftIdProvider = StateProvider<String?>((ref) => null);

class FreestyleNotifier extends Notifier<FreestyleProject?> {
  @override
  FreestyleProject? build() => null;

  /// Undo/redo history — snapshots taken on every state-changing action
  /// EXCEPT live drag ticks (see [updateItemTransform]), so dragging an
  /// item for 2 seconds is one undo step, not hundreds.
  final List<FreestyleProject> _undoStack = [];
  final List<FreestyleProject> _redoStack = [];

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;

  void _pushHistory() {
    final current = state;
    if (current == null) return;
    _undoStack.add(current);
    if (_undoStack.length > _maxHistory) _undoStack.removeAt(0);
    _redoStack.clear();
  }

  static const _maxHistory = 50;

  void undo() {
    if (_undoStack.isEmpty) return;
    final current = state;
    if (current != null) _redoStack.add(current);
    state = _undoStack.removeLast();
  }

  void redo() {
    if (_redoStack.isEmpty) return;
    final current = state;
    if (current != null) _undoStack.add(current);
    state = _redoStack.removeLast();
  }

  void start() {
    _undoStack.clear();
    _redoStack.clear();
    state = FreestyleProject.empty();
  }

  /// AI Blend's own entry point — starts a session with [path] as the
  /// locked base layer (see [FreestyleProject.backgroundImagePath]),
  /// instead of plain Freestyle's empty-canvas start. Every photo added
  /// afterward via [addImages] becomes a blend OVERLAY on top of it.
  void startWithBackground(String path) {
    _undoStack.clear();
    _redoStack.clear();
    state = FreestyleProject.empty().withBackgroundImage(path);
  }

  void replaceBackground(String path) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withBackgroundImage(path);
  }

  /// Theme pack: canvas color/ratio/filter + optional per-item frames.
  void applyTheme(CollageThemeSpec theme) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    var next = current
        .withBackgroundColor(theme.backgroundColor)
        .withCanvasRatio(theme.canvasRatio)
        .withFilter(theme.filterState);
    for (final item in current.items) {
      next = next.withUpdatedItem(
        item.id,
        (it) => theme.itemBorderColor == null
            ? it.copyWith(clearBorder: true)
            : it.copyWith(
                borderColor: theme.itemBorderColor,
                borderWidth: theme.itemBorderWidth,
                borderRoundness: theme.itemBorderRoundness,
              ),
      );
    }
    state = next;
  }

  /// Loads a saved draft back into the editor — same spot [start] sets a
  /// fresh empty session, just with the loaded project instead.
  void resume(FreestyleProject project) {
    _undoStack.clear();
    _redoStack.clear();
    state = project.withClampedPositions();
  }

  void clear() {
    _undoStack.clear();
    _redoStack.clear();
    state = null;
  }

  /// Decodes each image's actual pixel dimensions first so every new
  /// item's box is seeded with the image's real aspect ratio (see
  /// [FreestyleProject.withAddedImages]) instead of defaulting to a
  /// square box the image then floats inside of with visible letterboxed
  /// gaps.
  Future<void> addImages(List<String> paths) async {
    final aspects = await Future.wait(paths.map(_decodeAspectRatio));
    _pushHistory();
    final current = state ?? FreestyleProject.empty();
    state = current.withAddedImages(paths, aspects);
  }

  /// Reads only the image header (no pixel decode), so picking many large
  /// photos doesn't spike memory with full-size bitmaps.
  Future<double?> _decodeAspectRatio(String path) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    try {
      buffer = await ui.ImmutableBuffer.fromFilePath(path);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      return descriptor.width / descriptor.height;
    } catch (_) {
      return null;
    } finally {
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  /// Live drag/pinch/rotate ticks — deliberately NOT pushed to history
  /// individually; call [commitItemTransform] once the gesture ends to
  /// record the whole drag as a single undo step.
  void updateItemTransform(
    int id, {
    double? cx,
    double? cy,
    double? sizeFraction,
    double? rotation,
  }) {
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(
        cx: cx,
        cy: cy,
        sizeFraction: sizeFraction,
        rotation: rotation,
      ),
    );
  }

  /// Call once at gesture start, before the first [updateItemTransform]
  /// tick, so the pre-drag state becomes the single undo step.
  void commitItemTransform() => _pushHistory();

  void flipHorizontal(int id) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(flipH: !item.flipH),
    );
  }

  void flipVertical(int id) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(flipV: !item.flipV),
    );
  }

  void rotate90(int id) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(rotation: item.rotation + (3.1415926535 / 2)),
    );
  }

  void setBorder(int id, {int? color, double? width, double? roundness}) {
    _pushHistory();
    _applyBorder(id, color: color, width: width, roundness: roundness);
  }

  /// Live slider ticks while adjusting border width/roundness — not
  /// pushed to history individually (same reasoning as
  /// [updateItemTransform]).
  void updateBorderLive(int id, {double? width, double? roundness}) {
    _applyBorder(
      id,
      color: null,
      width: width,
      roundness: roundness,
      keepColor: true,
    );
  }

  void _applyBorder(
    int id, {
    int? color,
    double? width,
    double? roundness,
    bool keepColor = false,
  }) {
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(
        clearBorder: !keepColor && color == null,
        borderColor: keepColor ? item.borderColor : color,
        borderWidth: width,
        borderRoundness: roundness,
      ),
    );
  }

  void setOutline(int id, {int? color, double? width}) {
    _pushHistory();
    _applyOutline(id, color: color, width: width);
  }

  /// Live slider ticks while adjusting outline width — not pushed to
  /// history individually.
  void updateOutlineWidthLive(int id, double width) {
    _applyOutline(id, color: null, width: width, keepColor: true);
  }

  void _applyOutline(
    int id, {
    int? color,
    double? width,
    bool keepColor = false,
  }) {
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(
        clearOutline: !keepColor && color == null,
        outlineColor: keepColor ? item.outlineColor : color,
        outlineWidth: width,
      ),
    );
  }

  void setCropEnabled(int id, bool enabled) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(cropEnabled: enabled),
    );
  }

  /// Applies a ratio preset (Free/1:1/4:5/9:16/…) from the Crop tool —
  /// reshapes the item's own bounding box to that ratio (null = Free,
  /// keeps whatever shape the box already has) and resets zoom/pan so the
  /// new shape starts centered, matching InShot's own crop-ratio buttons.
  void setCropAspect(int id, double? aspect) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(
        cropEnabled: true,
        clearCropAspect: aspect == null,
        cropAspect: aspect,
        cropZoom: 1.0,
        cropPanX: 0.0,
        cropPanY: 0.0,
      ),
    );
  }

  /// Live crop pan/zoom ticks — same "don't push every frame" rule as
  /// [updateItemTransform]; call [commitItemTransform] at gesture start.
  void updateItemCrop(int id, {double? zoom, double? panX, double? panY}) {
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(cropZoom: zoom, cropPanX: panX, cropPanY: panY),
    );
  }

  void startEraseStroke(int id, double strokeWidth) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(
        eraseStrokes: [
          ...item.eraseStrokes,
          DoodleStroke(
            points: const [],
            colorArgb: 0x00000000,
            strokeWidth: strokeWidth,
            isEraser: true,
          ),
        ],
      ),
    );
  }

  /// Live stroke ticks while dragging — not pushed to history individually
  /// (the stroke's start was already recorded by [startEraseStroke]).
  void appendToEraseStroke(int id, DoodlePoint point) {
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(id, (item) {
      if (item.eraseStrokes.isEmpty) return item;
      final strokes = [...item.eraseStrokes];
      strokes[strokes.length - 1] = strokes.last.withPoint(point);
      return item.copyWith(eraseStrokes: strokes);
    });
  }

  void undoLastEraseStroke(int id) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(id, (item) {
      if (item.eraseStrokes.isEmpty) return item;
      final strokes = [...item.eraseStrokes]..removeLast();
      return item.copyWith(eraseStrokes: strokes);
    });
  }

  void clearEraseStrokes(int id) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(eraseStrokes: const []),
    );
  }

  /// Live feather-slider ticks — not pushed to history individually; call
  /// [setEraseFeather] once on `onChangeEnd`, same split as opacity.
  void setEraseFeatherLive(int id, double feather) {
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(eraseFeather: feather),
    );
  }

  void setEraseFeather(int id, double feather) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(eraseFeather: feather),
    );
  }

  /// AI Blend's "Blend" tool — see [FreestyleItem.blendModeIndex]'s doc
  /// comment for why this lives on the shared model instead of a parallel
  /// one.
  void setItemBlendMode(int id, BlendMode mode) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(blendModeIndex: mode.index),
    );
  }

  /// Live opacity slider ticks — not pushed to history individually, same
  /// reasoning as [updateOutlineWidthLive]; call [setItemOpacity] once on
  /// `onChangeEnd` to record the whole drag as a single undo step.
  void setItemOpacityLive(int id, double opacity) {
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(opacity: opacity),
    );
  }

  void setItemOpacity(int id, double opacity) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(opacity: opacity),
    );
  }

  /// Live edge-feather ticks — commit with [setItemEdgeFeather] on change end.
  void setItemEdgeFeatherLive(int id, double feather) {
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(edgeFeather: feather),
    );
  }

  void setItemEdgeFeather(int id, double feather) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(edgeFeather: feather),
    );
  }

  void replaceImage(int id, String newPath) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      // A replaced photo invalidates any manual cutout done on the old one.
      (item) => item.copyWith(imagePath: newPath, eraseStrokes: const []),
    );
  }

  /// ML Kit selfie segmenter → transparent PNG, then swaps the item image.
  Future<bool> applyMlCutout(int id) async {
    final current = state;
    if (current == null) return false;
    FreestyleItem? item;
    for (final candidate in current.items) {
      if (candidate.id == id) {
        item = candidate;
        break;
      }
    }
    if (item == null) return false;
    if (ref.read(freestyleMlCutoutBusyProvider)) return false;
    ref.read(freestyleMlCutoutBusyProvider.notifier).state = true;
    try {
      final outPath = await SelfieCutoutProcessor.process(
        sourcePath: item.imagePath,
        mode: SelfieCutoutMode.removeBackground,
      );
      if (state == null) return false;
      replaceImage(id, outPath);
      return true;
    } catch (_) {
      return false;
    } finally {
      ref.read(freestyleMlCutoutBusyProvider.notifier).state = false;
    }
  }

  void removeItem(int id) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withRemovedItem(id);
  }

  void bringToFront(int id) {
    final current = state;
    if (current == null) return;
    state = current.withItemBroughtToFront(id);
  }

  void sendToBack(int id) {
    final current = state;
    if (current == null) return;
    state = current.withItemSentToBack(id);
  }

  void duplicateItem(int id) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withDuplicatedItem(id);
  }

  void centerItem(int id) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withItemCentered(id);
  }

  void setBackgroundColor(int argb) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withBackgroundColor(argb);
  }

  void setCanvasRatio(double ratio) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withCanvasRatio(ratio);
  }

  // Whole-canvas Border/Filter/Text/Sticker/Doodle overlay — same
  // provider-level shape as CollageNotifier's own overlay methods, reused
  // here instead of reimplemented.

  void setCanvasBorder({bool clear = false, int? color, double? width}) {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withBorder(clear: clear, color: color, width: width);
  }

  void updateFilter(ClipFilterState filter) {
    final current = state;
    if (current == null) return;
    state = current.withFilter(filter);
  }

  void addText(TextLayer layer) {
    _pushHistory();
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
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withRemovedText(id);
  }

  void addOverlaySticker(StickerLayer layer) {
    _pushHistory();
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
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withRemovedSticker(id);
  }

  void addDoodleStroke(DoodleStroke stroke) {
    _pushHistory();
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
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withoutLastDoodleStroke();
  }

  void clearDoodle() {
    _pushHistory();
    final current = state;
    if (current == null) return;
    state = current.withClearedDoodle();
  }
}
