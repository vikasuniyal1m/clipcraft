// Riverpod state for the single active photo editing session.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../collage/models/collage_project.dart' show CollageCellTransform;
import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../data/photo_draft_repository.dart';
import '../ml/face_beauty_processor.dart';
import '../ml/magic_erase_processor.dart';
import '../ml/object_detection_processor.dart';
import '../ml/pose_detection_processor.dart';
import '../ml/selfie_cutout_processor.dart';
import '../models/photo_creative_mode.dart';
import '../utils/outpaint_baker.dart';
import '../utils/sky_replacer.dart';
import '../utils/style_filter_processor.dart';
import '../models/doodle_stroke.dart';
import '../models/frame_shape.dart';
import '../models/photo_project.dart';

final photoDraftRepositoryProvider = Provider<PhotoDraftRepository>(
  (ref) => PhotoDraftRepository(),
);

/// True while a selfie-segmentation cutout is being computed — lets the UI
/// show a spinner over the Cutout panel without blocking the rest of the
/// editor.
final photoCutoutBusyProvider = StateProvider<bool>((ref) => false);

/// True while face detection/beauty is being computed.
final photoFaceBeautyBusyProvider = StateProvider<bool>((ref) => false);

/// Set by [PhotoEditorNotifier.setFaceBeautyMode] when ML Kit found no face
/// in the photo, so the UI can surface a one-off message; cleared on the
/// next successful run or mode change.
final photoFaceBeautyErrorProvider = StateProvider<String?>((ref) => null);

/// True while object detection (blur/boxes/smart-crop) is running.
final photoObjectBusyProvider = StateProvider<bool>((ref) => false);

/// One-off status message from the last object-detection action (e.g.
/// "No object detected", or "Cropped to: dog") — the UI shows it as a
/// SnackBar and should clear it back to null once shown.
final photoObjectMessageProvider = StateProvider<String?>((ref) => null);

/// True while OCR text scanning is running.
final photoTextScanBusyProvider = StateProvider<bool>((ref) => false);

/// True while pose detection is running.
final photoPoseBusyProvider = StateProvider<bool>((ref) => false);

/// Set when ML Kit found no body pose in the photo.
final photoPoseErrorProvider = StateProvider<String?>((ref) => null);

/// True while a Creative bake (sky replacement / style filter) is running.
final photoCreativeBusyProvider = StateProvider<bool>((ref) => false);

/// True while Magic Erase heal is running.
final photoMagicEraseBusyProvider = StateProvider<bool>((ref) => false);

/// Id of the draft currently being edited (null for a brand-new photo) —
/// lets Save-as-Draft overwrite the same entry instead of duplicating it.
final activePhotoDraftIdProvider = StateProvider<String?>((ref) => null);

/// Holds the in-progress [PhotoProject], or null before an image is picked.
final photoEditorProvider =
    NotifierProvider<PhotoEditorNotifier, PhotoProject?>(
      PhotoEditorNotifier.new,
    );

class PhotoEditorNotifier extends Notifier<PhotoProject?> {
  final List<PhotoProject> _undoStack = [];
  final List<PhotoProject> _redoStack = [];
  static const int _maxHistory = 40;

  @override
  PhotoProject? build() => null;

  /// True when [undo] can restore a prior project snapshot.
  bool get canUndo => _undoStack.isNotEmpty;

  /// True when [redo] can re-apply an undone snapshot.
  bool get canRedo => _redoStack.isNotEmpty;

  void _clearHistory() {
    _undoStack.clear();
    _redoStack.clear();
  }

  void _commit(PhotoProject next, {bool record = true}) {
    final current = state;
    if (record && current != null) {
      _undoStack.add(current);
      if (_undoStack.length > _maxHistory) {
        _undoStack.removeAt(0);
      }
      _redoStack.clear();
    }
    state = next;
  }

  /// Restores the previous project snapshot.
  void undo() {
    final current = state;
    if (current == null || _undoStack.isEmpty) return;
    _redoStack.add(current);
    state = _undoStack.removeLast();
  }

  /// Re-applies the last undone snapshot.
  void redo() {
    final current = state;
    if (_redoStack.isEmpty) return;
    if (current != null) _undoStack.add(current);
    state = _redoStack.removeLast();
  }

  /// Starts a fresh session with the picked image.
  void start(String imagePath) {
    _clearHistory();
    state = PhotoProject(imagePath: imagePath);
  }

  /// Resumes an in-progress session saved by [PhotoDraftRepository].
  ///
  /// Also pulls any sticker/text overlay whose saved position lies
  /// outside its touchable bounds back into range — see the matching
  /// clamp in TransformableStickerLayer/TransformableTextLayer's
  /// onScaleEnd. Flutter only hit-tests within a RenderBox's own
  /// laid-out size, so a position left outside those bounds (saved
  /// before the clamp existed) is permanently untouchable until pulled
  /// back in.
  void resume(PhotoProject project) {
    _clearHistory();
    state = project.copyWith(
      textLayers: [
        for (final layer in project.textLayers)
          layer.copyWith(
            x: layer.x.clamp(-1.0, 1.0),
            y: layer.y.clamp(-1.0, 1.0),
          ),
      ],
      stickerLayers: [
        for (final layer in project.stickerLayers)
          layer.copyWith(
            x: layer.x.clamp(-1.0, 1.0),
            y: layer.y.clamp(-1.0, 1.0),
          ),
      ],
    );
  }

  /// Clears the session (call after export or when leaving the editor).
  void clear() {
    _clearHistory();
    state = null;
  }

  void updateFilter(ClipFilterState filter) {
    final current = state;
    if (current == null) return;
    _commit(current.copyWith(filter: filter));
  }

  void addText(TextLayer layer) {
    final current = state;
    if (current == null) return;
    _commit(current.copyWith(textLayers: [...current.textLayers, layer]));
  }

  void updateText(TextLayer layer) {
    final current = state;
    if (current == null) return;
    _commit(
      current.copyWith(
        textLayers: [
          for (final existing in current.textLayers)
            if (existing.id == layer.id) layer else existing,
        ],
      ),
    );
  }

  void removeText(String id) {
    final current = state;
    if (current == null) return;
    _commit(
      current.copyWith(
        textLayers:
            current.textLayers.where((layer) => layer.id != id).toList(),
      ),
    );
  }

  void addSticker(StickerLayer layer) {
    final current = state;
    if (current == null) return;
    _commit(
      current.copyWith(stickerLayers: [...current.stickerLayers, layer]),
    );
  }

  void updateSticker(StickerLayer layer) {
    final current = state;
    if (current == null) return;
    _commit(
      current.copyWith(
        stickerLayers: [
          for (final existing in current.stickerLayers)
            if (existing.id == layer.id) layer else existing,
        ],
      ),
    );
  }

  void removeSticker(String id) {
    final current = state;
    if (current == null) return;
    _commit(
      current.copyWith(
        stickerLayers:
            current.stickerLayers.where((layer) => layer.id != id).toList(),
      ),
    );
  }

  void rotateClockwise() {
    final current = state;
    if (current == null) return;
    _commit(
      current.copyWith(
        rotationQuarterTurns: current.rotationQuarterTurns + 1,
      ),
    );
  }

  /// Sets absolute 90° turns (0..3) for the Photo Rotate tool Angle control.
  void setRotationQuarterTurns(int turns) {
    final current = state;
    if (current == null) return;
    _commit(current.copyWith(rotationQuarterTurns: turns % 4));
  }

  void toggleFlipH() {
    final current = state;
    if (current == null) return;
    _commit(current.copyWith(flipH: !current.flipH));
  }

  void setCropRatio(double? ratio) {
    final current = state;
    if (current == null) return;
    _commit(
      ratio == null
          ? current.copyWith(clearCropRatio: true)
          : current.copyWith(cropRatio: ratio),
    );
  }

  /// Undoes every crop adjustment — ratio, drag-box, and pinch pan/zoom —
  /// back to the original, uncropped photo.
  void resetCrop() {
    final current = state;
    if (current == null) return;
    _commit(
      current.copyWith(
        clearCropRatio: true,
        cropBox: PhotoCropBox.full,
        cropImageTransform: CollageCellTransform.identity,
      ),
    );
  }

  void setCanvasRatio(double? ratio) {
    final current = state;
    if (current == null) return;
    _commit(
      ratio == null
          ? current.copyWith(clearCanvasRatio: true)
          : current.copyWith(canvasRatio: ratio),
    );
  }

  /// Default inset applied the first time a background is chosen, so the
  /// effect is visible immediately without the user having to also find
  /// and drag the Padding slider.
  static const _kDefaultBackgroundPadding = 0.1;

  void setCanvasBackgroundColor(int argb) {
    final current = state;
    if (current == null) return;
    _commit(
      current.copyWith(
        canvasBackgroundColor: argb,
        clearBackgroundFill: true,
        clearBackgroundImage: true,
        canvasPadding: current.canvasPadding > 0
            ? null
            : _kDefaultBackgroundPadding,
      ),
    );
  }

  void setBackgroundFill(String? presetId) {
    final current = state;
    if (current == null) return;
    _commit(
      presetId == null
          ? current.copyWith(clearBackgroundFill: true)
          : current.copyWith(
              backgroundFillId: presetId,
              clearBackgroundImage: true,
              canvasPadding: current.canvasPadding > 0
                  ? null
                  : _kDefaultBackgroundPadding,
            ),
    );
  }

  /// Custom gallery image as canvas background (cutout / expand look).
  void setBackgroundImage(String? path) {
    final current = state;
    if (current == null) return;
    _commit(
      path == null
          ? current.copyWith(clearBackgroundImage: true)
          : current.copyWith(
              backgroundImagePath: path,
              clearBackgroundFill: true,
              canvasRatio: current.canvasRatio ?? 1.0,
              canvasPadding: current.canvasPadding > 0
                  ? null
                  : _kDefaultBackgroundPadding,
            ),
    );
  }

  /// Expand / outpaint — bakes mirrored+blurred margins into a new PNG.
  ///
  /// Returns `true` when a real baked PNG was written; `false` when the soft
  /// padding fallback was used (or nothing changed).
  Future<bool> expandCanvas({double padding = 0.18}) async {
    final current = state;
    if (current == null) return false;
    try {
      final baked = await bakeOutpaintExpand(
        sourcePath: current.renderImagePath,
        padFraction: padding,
      );
      _commit(
        current.copyWith(
          imagePath: baked,
          clearCutout: true,
          clearFaceBeauty: true,
          clearObjectMode: true,
          clearPoseMode: true,
          clearCreative: true,
          canvasRatio: current.canvasRatio ?? 1.0,
          canvasPadding: 0,
        ),
      );
      return true;
    } catch (_) {
      // Fallback: soft canvas padding + blur BG if bake fails.
      _commit(
        current.copyWith(
          canvasRatio: current.canvasRatio ?? 1.0,
          canvasPadding: padding.clamp(0.05, 0.4),
          backgroundFillId: current.backgroundImagePath == null
              ? (current.backgroundFillId ?? 'blur_classic')
              : current.backgroundFillId,
        ),
      );
      return false;
    }
  }

  void setCanvasPadding(double value) {
    final current = state;
    if (current == null) return;
    _commit(current.copyWith(canvasPadding: value.clamp(0.0, 0.4)));
  }

  void setFrame(int? color, {double? width}) {
    final current = state;
    if (current == null) return;
    _commit(
      color == null
          ? current.copyWith(clearFrameColor: true, frameWidth: width)
          : current.copyWith(frameColor: color, frameWidth: width),
    );
  }

  void addDoodleStroke(DoodleStroke stroke) {
    final current = state;
    if (current == null) return;
    _commit(
      current.copyWith(doodleStrokes: [...current.doodleStrokes, stroke]),
    );
  }

  void appendToLastDoodleStroke(DoodlePoint point) {
    final current = state;
    if (current == null || current.doodleStrokes.isEmpty) return;
    final strokes = [...current.doodleStrokes];
    strokes[strokes.length - 1] = strokes.last.withPoint(point);
    // Live stroke points — don't push undo every frame.
    state = current.copyWith(doodleStrokes: strokes);
  }

  void undoLastDoodleStroke() {
    // Prefer full project undo when history exists.
    if (canUndo) {
      undo();
      return;
    }
    final current = state;
    if (current == null || current.doodleStrokes.isEmpty) return;
    final strokes = [...current.doodleStrokes]..removeLast();
    state = current.copyWith(doodleStrokes: strokes);
  }

  void clearDoodle() {
    final current = state;
    if (current == null) return;
    _commit(current.copyWith(doodleStrokes: const []));
  }

  void setEffect(String? id) {
    final current = state;
    if (current == null) return;
    _commit(
      id == null
          ? current.copyWith(clearEffect: true)
          : current.copyWith(effectId: id),
    );
  }

  void setEffectIntensity(double value) {
    final current = state;
    if (current == null) return;
    _commit(current.copyWith(effectIntensity: value.clamp(0.0, 1.0)));
  }

  void setFrameShape(FrameShapeId id) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(
      frameShapeId: id,
      // Not .identity — at scale 1.0 cover-fit leaves ZERO slack to pan, so
      // dragging right after picking a shape does nothing until the user
      // first pinches in manually. Starting slightly zoomed in gives
      // immediate room to reposition (e.g. center a face) without that.
      frameImageTransform: id == FrameShapeId.none
          ? CollageCellTransform.identity
          : const CollageCellTransform(scale: 1.35),
    );
  }

  void setFrameShapeScale(double value) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(frameShapeScale: value.clamp(0.3, 1.0));
  }

  void setFrameImageTransform(CollageCellTransform transform) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(frameImageTransform: transform);
  }

  void setCropImageTransform(CollageCellTransform transform) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(cropImageTransform: transform);
  }

  void setCropBox(PhotoCropBox box) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(cropBox: box);
  }

  /// Runs ML Kit selfie segmentation on the original photo and bakes
  /// [mode]'s background effect into a new file, then switches rendering
  /// over to it. A no-op while another cutout request is still running —
  /// the busy flag guards against overlapping ML Kit calls from rapid
  /// taps.
  Future<void> setCutoutMode(SelfieCutoutMode mode) async {
    final current = state;
    if (current == null) return;
    if (mode == SelfieCutoutMode.none) {
      _commit(current.copyWith(clearCutout: true));
      return;
    }
    if (ref.read(photoCutoutBusyProvider)) return;
    ref.read(photoCutoutBusyProvider.notifier).state = true;
    state = current.copyWith(
      cutoutMode: mode,
      cutoutImagePath: null,
      clearFaceBeauty: true,
      clearObjectMode: true,
      clearPoseMode: true,
      clearCreative: true,
    );
    try {
      final outPath = await SelfieCutoutProcessor.process(
        sourcePath: current.imagePath,
        mode: mode,
      );
      if (state?.imagePath != current.imagePath) return;
      _commit(
        current.copyWith(
          cutoutMode: mode,
          cutoutImagePath: outPath,
          clearFaceBeauty: true,
          clearObjectMode: true,
          clearPoseMode: true,
          clearCreative: true,
        ),
      );
    } catch (_) {
      if (state?.imagePath == current.imagePath) {
        state = current;
      }
    } finally {
      ref.read(photoCutoutBusyProvider.notifier).state = false;
    }
  }

  /// Runs ML Kit face detection and bakes [mode]'s effect (skin smoothing
  /// or a face-mesh overlay) into a new file. Sets
  /// [photoFaceBeautyErrorProvider] instead of throwing when no face is
  /// found, so the caller's UI can show that inline rather than crashing.
  Future<void> setFaceBeautyMode(
    FaceBeautyMode mode, {
    double? intensity,
  }) async {
    final current = state;
    if (current == null) return;
    if (mode == FaceBeautyMode.none) {
      _commit(current.copyWith(clearFaceBeauty: true));
      return;
    }
    if (ref.read(photoFaceBeautyBusyProvider)) return;
    ref.read(photoFaceBeautyBusyProvider.notifier).state = true;
    ref.read(photoFaceBeautyErrorProvider.notifier).state = null;
    try {
      final isFirstTurnOn = intensity == null &&
          mode == FaceBeautyMode.smoothSkin &&
          current.faceBeautyMode != FaceBeautyMode.smoothSkin;
      final effectiveIntensity = isFirstTurnOn
          ? await FaceBeautyProcessor.suggestIntensity(current.imagePath)
          : (intensity ?? current.faceBeautyIntensity);
      state = current.copyWith(
        faceBeautyMode: mode,
        faceBeautyIntensity: effectiveIntensity,
        faceBeautyImagePath: null,
        clearCutout: true,
        clearObjectMode: true,
        clearPoseMode: true,
        clearCreative: true,
      );
      final outPath = await FaceBeautyProcessor.process(
        sourcePath: current.imagePath,
        mode: mode,
        intensity: effectiveIntensity,
      );
      if (state?.imagePath != current.imagePath) return;
      _commit(
        current.copyWith(
          faceBeautyMode: mode,
          faceBeautyIntensity: effectiveIntensity,
          faceBeautyImagePath: outPath,
          clearCutout: true,
          clearObjectMode: true,
          clearPoseMode: true,
          clearCreative: true,
        ),
      );
    } on NoFaceDetectedException {
      if (state?.imagePath == current.imagePath) {
        state = current.copyWith(clearFaceBeauty: true);
      }
      ref.read(photoFaceBeautyErrorProvider.notifier).state =
          'No face detected in this photo.';
    } catch (_) {
      if (state?.imagePath == current.imagePath) {
        state = current;
      }
      ref.read(photoFaceBeautyErrorProvider.notifier).state =
          'Could not process face beauty for this photo.';
    } finally {
      ref.read(photoFaceBeautyBusyProvider.notifier).state = false;
    }
  }

  /// Mirrors the slider's live value onto state WITHOUT re-running ML Kit —
  /// keeps the slider thumb responsive while dragging; [setFaceBeautyIntensity]
  /// does the actual (expensive) recompute once the drag ends.
  void previewFaceBeautyIntensity(double value) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(faceBeautyIntensity: value);
  }

  /// Updates the smoothing strength and recomputes against the current
  /// mode — called on slider release, not every drag tick, so ML Kit only
  /// re-runs once per gesture.
  Future<void> setFaceBeautyIntensity(double value) async {
    final current = state;
    if (current == null) return;
    final mode = current.faceBeautyMode;
    if (mode != FaceBeautyMode.smoothSkin &&
        mode != FaceBeautyMode.softMakeup) {
      return;
    }
    await setFaceBeautyMode(mode, intensity: value);
  }

  /// Runs ML Kit object detection and bakes [mode] (privacy blur over every
  /// detected object, or labeled bounding boxes) into a new file.
  Future<void> setObjectMode(ObjectDetectionMode mode) async {
    final current = state;
    if (current == null) return;
    if (mode == ObjectDetectionMode.none) {
      _commit(current.copyWith(clearObjectMode: true));
      return;
    }
    if (ref.read(photoObjectBusyProvider)) return;
    ref.read(photoObjectBusyProvider.notifier).state = true;
    state = current.copyWith(
      objectMode: mode,
      objectImagePath: null,
      clearCutout: true,
      clearFaceBeauty: true,
      clearPoseMode: true,
      clearCreative: true,
    );
    try {
      final outPath = await ObjectDetectionProcessor.process(
        sourcePath: current.imagePath,
        mode: mode,
      );
      if (state?.imagePath != current.imagePath) return;
      _commit(
        current.copyWith(
          objectMode: mode,
          objectImagePath: outPath,
          clearCutout: true,
          clearFaceBeauty: true,
          clearPoseMode: true,
          clearCreative: true,
        ),
      );
    } on NoObjectDetectedException {
      if (state?.imagePath == current.imagePath) {
        state = current.copyWith(clearObjectMode: true);
      }
      ref.read(photoObjectMessageProvider.notifier).state =
          'No object detected in this photo.';
    } catch (_) {
      if (state?.imagePath == current.imagePath) {
        state = current;
      }
      ref.read(photoObjectMessageProvider.notifier).state =
          'Could not process objects in this photo.';
    } finally {
      ref.read(photoObjectBusyProvider.notifier).state = false;
    }
  }

  /// Runs ML Kit pose detection and bakes a skeleton overlay into a new
  /// file. Sets [photoPoseErrorProvider] instead of throwing when no body
  /// pose is found.
  Future<void> setPoseMode(PoseOverlayMode mode) async {
    final current = state;
    if (current == null) return;
    if (mode == PoseOverlayMode.none) {
      state = current.copyWith(clearPoseMode: true);
      return;
    }
    if (ref.read(photoPoseBusyProvider)) return;
    ref.read(photoPoseBusyProvider.notifier).state = true;
    ref.read(photoPoseErrorProvider.notifier).state = null;
    state = current.copyWith(
      poseMode: mode,
      poseImagePath: null,
      clearCutout: true,
      clearFaceBeauty: true,
      clearObjectMode: true,
      clearCreative: true,
    );
    try {
      final outPath = await PoseDetectionProcessor.bakeSkeleton(
        current.imagePath,
      );
      if (state?.imagePath != current.imagePath) return;
      state = state?.copyWith(poseMode: mode, poseImagePath: outPath);
    } on NoPoseDetectedException {
      if (state?.imagePath == current.imagePath) {
        state = state?.copyWith(clearPoseMode: true);
      }
      ref.read(photoPoseErrorProvider.notifier).state =
          'No body pose detected in this photo.';
    } finally {
      ref.read(photoPoseBusyProvider.notifier).state = false;
    }
  }

  /// Sky replacement (color-heuristic mask + gradient) or a style-transfer
  /// look-alike filter (cartoon/sketch/oil painting via classic pixel
  /// processing) — both share one bake slot since they're mutually
  /// exclusive with each other and with Cutout/Face/Object/Pose.
  Future<void> setCreativeMode(PhotoCreativeMode mode) async {
    final current = state;
    if (current == null) return;
    if (mode == PhotoCreativeMode.none) {
      _commit(current.copyWith(clearCreative: true));
      return;
    }
    if (ref.read(photoCreativeBusyProvider)) return;
    ref.read(photoCreativeBusyProvider.notifier).state = true;
    state = current.copyWith(
      creativeMode: mode,
      creativeImagePath: null,
      clearCutout: true,
      clearFaceBeauty: true,
      clearObjectMode: true,
      clearPoseMode: true,
    );
    try {
      String outPath;
      switch (mode) {
        case PhotoCreativeMode.skyBlue:
          outPath = await replaceSky(sourcePath: current.imagePath, preset: SkyPreset.blueSky);
        case PhotoCreativeMode.skySunset:
          outPath = await replaceSky(sourcePath: current.imagePath, preset: SkyPreset.sunset);
        case PhotoCreativeMode.skyDramatic:
          outPath = await replaceSky(sourcePath: current.imagePath, preset: SkyPreset.dramatic);
        case PhotoCreativeMode.styleCartoon:
          outPath = await StyleFilterProcessor.bake(sourcePath: current.imagePath, mode: StyleFilterMode.cartoon);
        case PhotoCreativeMode.styleSketch:
          outPath = await StyleFilterProcessor.bake(sourcePath: current.imagePath, mode: StyleFilterMode.sketch);
        case PhotoCreativeMode.styleOilPainting:
          outPath = await StyleFilterProcessor.bake(sourcePath: current.imagePath, mode: StyleFilterMode.oilPainting);
        case PhotoCreativeMode.none:
          return;
      }
      if (state?.imagePath != current.imagePath) return;
      _commit(
        current.copyWith(
          creativeMode: mode,
          creativeImagePath: outPath,
          clearCutout: true,
          clearFaceBeauty: true,
          clearObjectMode: true,
          clearPoseMode: true,
        ),
      );
    } on NoSkyDetectedException {
      if (state?.imagePath == current.imagePath) {
        state = current.copyWith(clearCreative: true);
      }
    } catch (_) {
      if (state?.imagePath == current.imagePath) {
        state = current;
      }
    } finally {
      ref.read(photoCreativeBusyProvider.notifier).state = false;
    }
  }

  /// Brush-mask Magic Erase — heals [strokes] on the current render image
  /// and replaces [PhotoProject.imagePath] with the baked PNG (undoable).
  Future<void> applyMagicErase(List<DoodleStroke> strokes) async {
    final current = state;
    if (current == null || strokes.isEmpty) return;
    if (ref.read(photoMagicEraseBusyProvider)) return;
    ref.read(photoMagicEraseBusyProvider.notifier).state = true;
    try {
      final outPath = await MagicEraseProcessor.process(
        sourcePath: current.renderImagePath,
        strokes: strokes,
      );
      if (state?.imagePath != current.imagePath) return;
      _commit(
        current.copyWith(
          imagePath: outPath,
          clearCutout: true,
          clearFaceBeauty: true,
          clearObjectMode: true,
          clearPoseMode: true,
          clearCreative: true,
        ),
      );
    } catch (_) {
      if (state?.imagePath == current.imagePath) {
        state = current;
      }
    } finally {
      ref.read(photoMagicEraseBusyProvider.notifier).state = false;
    }
  }

  /// Smart auto-crop: detects the most prominent object and sets a Free
  /// crop box around it (with padding) — a one-off action, not a
  /// persistent mode, so it reuses the existing Crop tool's own state
  /// instead of a new ML-baked image.
  Future<void> smartAutoCrop() async {
    final current = state;
    if (current == null) return;
    if (ref.read(photoObjectBusyProvider)) return;
    ref.read(photoObjectBusyProvider.notifier).state = true;
    try {
      final result = await ObjectDetectionProcessor.computeAutoCropFraction(
        current.imagePath,
      );
      if (state?.imagePath != current.imagePath) return;
      state = state?.copyWith(
        clearCropRatio: true,
        cropBox: PhotoCropBox(
          left: result.left,
          top: result.top,
          right: result.right,
          bottom: result.bottom,
        ),
      );
      ref.read(photoObjectMessageProvider.notifier).state =
          'Cropped to: ${result.label}';
    } on NoObjectDetectedException {
      ref.read(photoObjectMessageProvider.notifier).state =
          'No object detected in this photo.';
    } finally {
      ref.read(photoObjectBusyProvider.notifier).state = false;
    }
  }
}
