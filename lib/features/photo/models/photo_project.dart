// In-memory photo editing session — base image + filter + text/sticker layers
// + crop/rotate/canvas/frame/doodle adjustments.

import '../../collage/models/collage_project.dart' show CollageCellTransform;
import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../ml/face_beauty_processor.dart' show FaceBeautyMode;
import '../ml/object_detection_processor.dart' show ObjectDetectionMode;
import '../ml/pose_detection_processor.dart' show PoseOverlayMode;
import '../ml/selfie_cutout_processor.dart' show SelfieCutoutMode;
import 'doodle_stroke.dart';
import 'photo_creative_mode.dart';
import 'frame_shape.dart';

/// A manually-dragged crop rectangle, as fractions (0..1) of the FULL
/// source image (left/top/right/bottom) — used by "Free" crop so the user
/// can drag a resizable box directly, like InShot's crop handles, instead
/// of only pinch-zoom/pan.
class PhotoCropBox {
  const PhotoCropBox({
    this.left = 0.0,
    this.top = 0.0,
    this.right = 1.0,
    this.bottom = 1.0,
  });

  final double left;
  final double top;
  final double right;
  final double bottom;

  /// The whole image, uncropped.
  static const full = PhotoCropBox();

  bool get isFull =>
      left <= 0.0001 && top <= 0.0001 && right >= 0.9999 && bottom >= 0.9999;

  double get width => right - left;
  double get height => bottom - top;

  PhotoCropBox copyWith({
    double? left,
    double? top,
    double? right,
    double? bottom,
  }) {
    return PhotoCropBox(
      left: left ?? this.left,
      top: top ?? this.top,
      right: right ?? this.right,
      bottom: bottom ?? this.bottom,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PhotoCropBox &&
      other.left == left &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  factory PhotoCropBox.fromJson(Map<String, dynamic>? json) {
    if (json == null) return full;
    return PhotoCropBox(
      left: (json['left'] as num?)?.toDouble() ?? 0.0,
      top: (json['top'] as num?)?.toDouble() ?? 0.0,
      right: (json['right'] as num?)?.toDouble() ?? 1.0,
      bottom: (json['bottom'] as num?)?.toDouble() ?? 1.0,
    );
  }

  Map<String, dynamic> toJson() => {
    'left': left,
    'top': top,
    'right': right,
    'bottom': bottom,
  };
}

/// A single photo editing session (not persisted — export-and-discard).
class PhotoProject {
  const PhotoProject({
    required this.imagePath,
    this.filter = ClipFilterState.identity,
    this.textLayers = const [],
    this.stickerLayers = const [],
    this.rotationQuarterTurns = 0,
    this.flipH = false,
    this.cropRatio,
    this.cropImageTransform = CollageCellTransform.identity,
    this.cropBox = PhotoCropBox.full,
    this.canvasRatio,
    this.canvasBackgroundColor = 0xFFFFFFFF,
    this.frameColor,
    this.frameWidth = 16,
    this.doodleStrokes = const [],
    this.effectId,
    this.effectIntensity = 0.6,
    this.frameShapeId = FrameShapeId.none,
    this.frameShapeScale = 0.85,
    this.frameImageTransform = CollageCellTransform.identity,
    this.backgroundFillId,
    this.backgroundImagePath,
    this.canvasPadding = 0.0,
    this.cutoutMode = SelfieCutoutMode.none,
    this.cutoutImagePath,
    this.faceBeautyMode = FaceBeautyMode.none,
    this.faceBeautyIntensity = 0.6,
    this.faceBeautyImagePath,
    this.objectMode = ObjectDetectionMode.none,
    this.objectImagePath,
    this.poseMode = PoseOverlayMode.none,
    this.poseImagePath,
    this.creativeMode = PhotoCreativeMode.none,
    this.creativeImagePath,
  });

  /// Local file path of the source image.
  final String imagePath;

  /// Selfie-segmentation background effect (remove/green-screen/neon
  /// outline); `none` = no cutout, render [imagePath] as-is.
  final SelfieCutoutMode cutoutMode;

  /// Baked-in cutout result for [cutoutMode] (a PNG with the background
  /// already removed/replaced) — null while [cutoutMode] is `none`, or
  /// briefly while a newly-picked mode is still processing.
  final String? cutoutImagePath;

  /// Face-beauty background effect (skin smoothing/face mesh); `none` = no
  /// effect. Mutually exclusive with [cutoutMode] — picking one clears the
  /// other, since both bake into [renderImagePath] and stacking them would
  /// need re-running whichever ran first on the other's already-baked
  /// output.
  final FaceBeautyMode faceBeautyMode;

  /// Strength of [FaceBeautyMode.smoothSkin] (0..1); unused by faceMesh.
  final double faceBeautyIntensity;

  /// Baked-in result for [faceBeautyMode] — null while it's `none`, or
  /// briefly while a newly-picked mode is still processing.
  final String? faceBeautyImagePath;

  /// Object-detection background effect (privacy blur/labeled boxes);
  /// `none` = no effect. Mutually exclusive with [cutoutMode] and
  /// [faceBeautyMode] for the same reason — all three bake into
  /// [renderImagePath].
  final ObjectDetectionMode objectMode;

  /// Baked-in result for [objectMode] — null while it's `none`, or briefly
  /// while a newly-picked mode is still processing.
  final String? objectImagePath;

  /// Pose-skeleton overlay bake; `none` = no overlay. Mutually exclusive
  /// with the other three ML bakes for the same reason as [objectMode].
  final PoseOverlayMode poseMode;

  /// Baked-in result for [poseMode] — null while it's `none`, or briefly
  /// while a newly-picked mode is still processing.
  final String? poseImagePath;

  /// Sky-replacement/style-filter bake; `none` = no effect. Mutually
  /// exclusive with the other four ML/heuristic bakes for the same reason
  /// as [objectMode].
  final PhotoCreativeMode creativeMode;

  /// Baked-in result for [creativeMode] — null while it's `none`, or
  /// briefly while a newly-picked mode is still processing.
  final String? creativeImagePath;

  /// What every renderer (preview/export/thumbnails) should actually
  /// decode — whichever bake (face beauty, cutout, object detection, pose,
  /// or creative) is ready, otherwise the plain source.
  String get renderImagePath =>
      faceBeautyImagePath ??
      cutoutImagePath ??
      objectImagePath ??
      poseImagePath ??
      creativeImagePath ??
      imagePath;

  /// Color filter / adjustments applied to the whole image.
  final ClipFilterState filter;

  /// Text overlays (reuses the video editor's [TextLayer] model; timeline
  /// fields are unused for photos).
  final List<TextLayer> textLayers;

  /// Sticker/emoji/PIP-image overlays (reuses [StickerLayer]; timeline
  /// fields unused). A PIP overlay is just a non-emoji sticker with
  /// [StickerLayer.sourcePath] set.
  final List<StickerLayer> stickerLayers;

  /// 0..3 — number of 90° clockwise turns applied to the base image.
  final int rotationQuarterTurns;

  /// Mirrors the base image horizontally (applied after rotation).
  final bool flipH;

  /// Crop target width/height; null = keep the source's own aspect (no
  /// forced ratio). Crop always cover-fits (fills the ratio, trimming
  /// overflow) — [cropImageTransform] is the manual pinch-to-zoom/drag-to-pan
  /// offset within that cover-fit, which is how "Free" crop lets the user
  /// pick exactly which part of the photo to keep.
  final double? cropRatio;

  /// Manual pan/zoom of the image within the crop frame (same convention as
  /// [frameImageTransform]) — lets the user manually adjust the crop, not
  /// just pick a fixed ratio.
  final CollageCellTransform cropImageTransform;

  /// Manually-dragged crop rectangle (InShot-style drag handles), used only
  /// when [cropRatio] is null (Free). Fractions of the full source image.
  final PhotoCropBox cropBox;

  /// Canvas width/height the (cropped) image is padded into; null = no
  /// canvas padding (export is exactly the cropped image). Canvas always
  /// contain-fits (whole image visible, [canvasBackgroundColor] fills the
  /// margins).
  final double? canvasRatio;

  /// ARGB background shown in the canvas margins when [backgroundFillId] is
  /// null (plain "Colors" tab fallback).
  final int canvasBackgroundColor;

  /// Selected [BackgroundPreset.id] (Blur/Gradient/Aesthetic/Pattern/
  /// Texture); null = plain [canvasBackgroundColor] fill.
  final String? backgroundFillId;

  /// Custom photo used as canvas background (beats presets when set).
  final String? backgroundImagePath;

  /// Shrinks the photo within the canvas (0..0.4) so the Background fill
  /// shows as a uniform border — otherwise a canvas ratio matching the
  /// photo's own aspect leaves no margin for the background to appear in.
  final double canvasPadding;

  /// ARGB frame/border color drawn around the final canvas edge; null = no
  /// frame.
  final int? frameColor;

  /// Frame thickness in output pixels.
  final double frameWidth;

  /// Freehand doodle strokes, drawn on top of the filtered image.
  final List<DoodleStroke> doodleStrokes;

  /// Selected [EffectDef.id] from the Effect catalog; null = no effect.
  final String? effectId;

  /// Effect strength (0..1).
  final double effectIntensity;

  /// Clips the photo into this shape (InShot-style "Frame" tool); `none` =
  /// no clip, the normal rectangular photo.
  final FrameShapeId frameShapeId;

  /// Shape size as a fraction of the canvas's shorter side.
  final double frameShapeScale;

  /// Pan/zoom of the image inside the shape (reuses the collage cell
  /// transform — same pinch-to-zoom/drag-to-pan convention).
  final CollageCellTransform frameImageTransform;

  bool get isEmpty =>
      rotationQuarterTurns == 0 &&
      !flipH &&
      cropRatio == null &&
      cropBox.isFull &&
      canvasRatio == null &&
      frameColor == null &&
      doodleStrokes.isEmpty &&
      effectId == null &&
      frameShapeId == FrameShapeId.none;

  PhotoProject copyWith({
    String? imagePath,
    ClipFilterState? filter,
    List<TextLayer>? textLayers,
    List<StickerLayer>? stickerLayers,
    int? rotationQuarterTurns,
    bool? flipH,
    double? cropRatio,
    bool clearCropRatio = false,
    CollageCellTransform? cropImageTransform,
    PhotoCropBox? cropBox,
    double? canvasRatio,
    bool clearCanvasRatio = false,
    int? canvasBackgroundColor,
    int? frameColor,
    bool clearFrameColor = false,
    double? frameWidth,
    List<DoodleStroke>? doodleStrokes,
    String? effectId,
    bool clearEffect = false,
    double? effectIntensity,
    FrameShapeId? frameShapeId,
    double? frameShapeScale,
    CollageCellTransform? frameImageTransform,
    String? backgroundFillId,
    bool clearBackgroundFill = false,
    String? backgroundImagePath,
    bool clearBackgroundImage = false,
    double? canvasPadding,
    SelfieCutoutMode? cutoutMode,
    String? cutoutImagePath,
    bool clearCutout = false,
    FaceBeautyMode? faceBeautyMode,
    double? faceBeautyIntensity,
    String? faceBeautyImagePath,
    bool clearFaceBeauty = false,
    ObjectDetectionMode? objectMode,
    String? objectImagePath,
    bool clearObjectMode = false,
    PoseOverlayMode? poseMode,
    String? poseImagePath,
    bool clearPoseMode = false,
    PhotoCreativeMode? creativeMode,
    String? creativeImagePath,
    bool clearCreative = false,
  }) {
    return PhotoProject(
      imagePath: imagePath ?? this.imagePath,
      filter: filter ?? this.filter,
      textLayers: textLayers ?? this.textLayers,
      stickerLayers: stickerLayers ?? this.stickerLayers,
      rotationQuarterTurns:
          (rotationQuarterTurns ?? this.rotationQuarterTurns) % 4,
      flipH: flipH ?? this.flipH,
      cropRatio: clearCropRatio ? null : (cropRatio ?? this.cropRatio),
      // Picking a new ratio resets the manual pan/zoom (old offset rarely
      // makes sense under a different aspect) unless the caller is the one
      // actively dragging/pinching (passes cropImageTransform itself).
      cropImageTransform:
          cropImageTransform ??
          ((cropRatio != null || clearCropRatio)
              ? CollageCellTransform.identity
              : this.cropImageTransform),
      // The drag-box only applies to Free crop — picking a fixed ratio
      // resets it so it doesn't silently re-apply if the user goes back.
      cropBox:
          cropBox ?? (cropRatio != null ? PhotoCropBox.full : this.cropBox),
      canvasRatio: clearCanvasRatio ? null : (canvasRatio ?? this.canvasRatio),
      canvasBackgroundColor:
          canvasBackgroundColor ?? this.canvasBackgroundColor,
      frameColor: clearFrameColor ? null : (frameColor ?? this.frameColor),
      frameWidth: frameWidth ?? this.frameWidth,
      doodleStrokes: doodleStrokes ?? this.doodleStrokes,
      effectId: clearEffect ? null : (effectId ?? this.effectId),
      effectIntensity: effectIntensity ?? this.effectIntensity,
      frameShapeId: frameShapeId ?? this.frameShapeId,
      frameShapeScale: frameShapeScale ?? this.frameShapeScale,
      frameImageTransform: frameImageTransform ?? this.frameImageTransform,
      backgroundFillId: clearBackgroundFill
          ? null
          : (backgroundFillId ?? this.backgroundFillId),
      backgroundImagePath: clearBackgroundImage
          ? null
          : (backgroundImagePath ?? this.backgroundImagePath),
      canvasPadding: canvasPadding ?? this.canvasPadding,
      cutoutMode: clearCutout
          ? SelfieCutoutMode.none
          : (cutoutMode ?? this.cutoutMode),
      cutoutImagePath: clearCutout
          ? null
          : (cutoutImagePath ?? this.cutoutImagePath),
      faceBeautyMode: clearFaceBeauty
          ? FaceBeautyMode.none
          : (faceBeautyMode ?? this.faceBeautyMode),
      faceBeautyIntensity: faceBeautyIntensity ?? this.faceBeautyIntensity,
      faceBeautyImagePath: clearFaceBeauty
          ? null
          : (faceBeautyImagePath ?? this.faceBeautyImagePath),
      objectMode: clearObjectMode
          ? ObjectDetectionMode.none
          : (objectMode ?? this.objectMode),
      objectImagePath: clearObjectMode
          ? null
          : (objectImagePath ?? this.objectImagePath),
      poseMode: clearPoseMode
          ? PoseOverlayMode.none
          : (poseMode ?? this.poseMode),
      poseImagePath: clearPoseMode
          ? null
          : (poseImagePath ?? this.poseImagePath),
      creativeMode: clearCreative
          ? PhotoCreativeMode.none
          : (creativeMode ?? this.creativeMode),
      creativeImagePath: clearCreative
          ? null
          : (creativeImagePath ?? this.creativeImagePath),
    );
  }

  factory PhotoProject.fromJson(Map<String, dynamic> json) {
    return PhotoProject(
      imagePath: json['imagePath'] as String,
      filter: ClipFilterState.fromJson(
        json['filter'] is Map
            ? Map<String, dynamic>.from(json['filter'] as Map)
            : null,
      ),
      textLayers: (json['textLayers'] as List? ?? [])
          .map((e) => TextLayer.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      stickerLayers: (json['stickerLayers'] as List? ?? [])
          .map(
            (e) => StickerLayer.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList(),
      rotationQuarterTurns: json['rotationQuarterTurns'] as int? ?? 0,
      flipH: json['flipH'] as bool? ?? false,
      cropRatio: (json['cropRatio'] as num?)?.toDouble(),
      cropImageTransform: CollageCellTransform.fromJson(
        json['cropImageTransform'] is Map
            ? Map<String, dynamic>.from(json['cropImageTransform'] as Map)
            : null,
      ),
      cropBox: PhotoCropBox.fromJson(
        json['cropBox'] is Map
            ? Map<String, dynamic>.from(json['cropBox'] as Map)
            : null,
      ),
      canvasRatio: (json['canvasRatio'] as num?)?.toDouble(),
      canvasBackgroundColor:
          json['canvasBackgroundColor'] as int? ?? 0xFFFFFFFF,
      frameColor: json['frameColor'] as int?,
      frameWidth: (json['frameWidth'] as num?)?.toDouble() ?? 16,
      doodleStrokes: (json['doodleStrokes'] as List? ?? [])
          .map(
            (e) => DoodleStroke.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList(),
      effectId: json['effectId'] as String?,
      effectIntensity: (json['effectIntensity'] as num?)?.toDouble() ?? 0.6,
      frameShapeId: FrameShapeId.values.firstWhere(
        (v) => v.name == json['frameShapeId'],
        orElse: () => FrameShapeId.none,
      ),
      frameShapeScale: (json['frameShapeScale'] as num?)?.toDouble() ?? 0.85,
      frameImageTransform: CollageCellTransform.fromJson(
        json['frameImageTransform'] is Map
            ? Map<String, dynamic>.from(json['frameImageTransform'] as Map)
            : null,
      ),
      backgroundFillId: json['backgroundFillId'] as String?,
      backgroundImagePath: json['backgroundImagePath'] as String?,
      canvasPadding: (json['canvasPadding'] as num?)?.toDouble() ?? 0.0,
      cutoutMode: SelfieCutoutMode.values.firstWhere(
        (v) => v.name == json['cutoutMode'],
        orElse: () => SelfieCutoutMode.none,
      ),
      cutoutImagePath: json['cutoutImagePath'] as String?,
      faceBeautyMode: FaceBeautyMode.values.firstWhere(
        (v) => v.name == json['faceBeautyMode'],
        orElse: () => FaceBeautyMode.none,
      ),
      faceBeautyIntensity:
          (json['faceBeautyIntensity'] as num?)?.toDouble() ?? 0.6,
      faceBeautyImagePath: json['faceBeautyImagePath'] as String?,
      objectMode: ObjectDetectionMode.values.firstWhere(
        (v) => v.name == json['objectMode'],
        orElse: () => ObjectDetectionMode.none,
      ),
      objectImagePath: json['objectImagePath'] as String?,
      poseMode: PoseOverlayMode.values.firstWhere(
        (v) => v.name == json['poseMode'],
        orElse: () => PoseOverlayMode.none,
      ),
      poseImagePath: json['poseImagePath'] as String?,
      creativeMode: PhotoCreativeMode.values.firstWhere(
        (v) => v.name == json['creativeMode'],
        orElse: () => PhotoCreativeMode.none,
      ),
      creativeImagePath: json['creativeImagePath'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'imagePath': imagePath,
    'filter': filter.toJson(),
    'textLayers': textLayers.map((t) => t.toJson()).toList(),
    'stickerLayers': stickerLayers.map((s) => s.toJson()).toList(),
    'rotationQuarterTurns': rotationQuarterTurns,
    'flipH': flipH,
    if (cropRatio != null) 'cropRatio': cropRatio,
    'cropImageTransform': cropImageTransform.toJson(),
    'cropBox': cropBox.toJson(),
    if (canvasRatio != null) 'canvasRatio': canvasRatio,
    'canvasBackgroundColor': canvasBackgroundColor,
    if (frameColor != null) 'frameColor': frameColor,
    'frameWidth': frameWidth,
    'doodleStrokes': doodleStrokes.map((d) => d.toJson()).toList(),
    if (effectId != null) 'effectId': effectId,
    'effectIntensity': effectIntensity,
    'frameShapeId': frameShapeId.name,
    'frameShapeScale': frameShapeScale,
    'frameImageTransform': frameImageTransform.toJson(),
    if (backgroundFillId != null) 'backgroundFillId': backgroundFillId,
    if (backgroundImagePath != null)
      'backgroundImagePath': backgroundImagePath,
    'canvasPadding': canvasPadding,
    'cutoutMode': cutoutMode.name,
    if (cutoutImagePath != null) 'cutoutImagePath': cutoutImagePath,
    'faceBeautyMode': faceBeautyMode.name,
    'faceBeautyIntensity': faceBeautyIntensity,
    if (faceBeautyImagePath != null)
      'faceBeautyImagePath': faceBeautyImagePath,
    'objectMode': objectMode.name,
    if (objectImagePath != null) 'objectImagePath': objectImagePath,
    'poseMode': poseMode.name,
    if (poseImagePath != null) 'poseImagePath': poseImagePath,
    'creativeMode': creativeMode.name,
    if (creativeImagePath != null) 'creativeImagePath': creativeImagePath,
  };
}
