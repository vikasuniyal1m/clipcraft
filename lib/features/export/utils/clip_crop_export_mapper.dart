// Maps [VideoClip] crop / rotation → FFmpeg + PVE export parameters.

import '../../editor/widgets/editor_crop_panel.dart';
import '../../projects/models/video_clip.dart';

/// Parsed crop state used by export backends.
class ClipCropExportSpec {
  const ClipCropExportSpec({
    required this.zoom,
    required this.offsetX,
    required this.offsetY,
    required this.aspectRatio,
    required this.rotationDegrees,
    this.flipHorizontal = false,
  });

  final double zoom;
  final double offsetX;
  final double offsetY;
  final double? aspectRatio;
  final int rotationDegrees;
  final bool flipHorizontal;

  bool get isIdentity =>
      (zoom - 1.0).abs() < 0.01 &&
      offsetX.abs() < 0.001 &&
      offsetY.abs() < 0.001 &&
      aspectRatio == null &&
      rotationDegrees % 360 == 0 &&
      !flipHorizontal;
}

/// Whether [clip] has any non-default crop or rotation.
bool clipHasCropTransform(VideoClip clip) =>
    !clipCropExportSpec(clip).isIdentity;

/// Normalized crop spec from a persisted [VideoClip].
ClipCropExportSpec clipCropExportSpec(VideoClip clip) {
  return ClipCropExportSpec(
    zoom: clip.cropPreviewZoom,
    offsetX: clip.cropOffsetX,
    offsetY: clip.cropOffsetY,
    aspectRatio: _aspectRatioFromKey(clip.cropAspectKey),
    rotationDegrees: clip.rotation,
    flipHorizontal: clip.flipHorizontal,
  );
}

/// From a live [CropDraft] plus optional persisted rotation base.
ClipCropExportSpec cropDraftExportSpec(
  CropDraft draft, {
  int baseRotationDegrees = 0,
  bool flipHorizontal = false,
}) {
  return ClipCropExportSpec(
    zoom: draft.previewZoom,
    offsetX: draft.offsetX,
    offsetY: draft.offsetY,
    aspectRatio: draft.aspect.aspectRatio,
    rotationDegrees: baseRotationDegrees + draft.rotationDegrees,
    flipHorizontal: flipHorizontal,
  );
}

double? _aspectRatioFromKey(String? key) {
  if (key == null) return null;
  for (final option in CropAspectOption.values) {
    if (option.name == key) return option.aspectRatio;
  }
  return null;
}

/// FFmpeg filters applied before scale/pad (crop + rotation).
String ffmpegClipCropFilterChain(ClipCropExportSpec spec) {
  if (spec.isIdentity) return '';

  final parts = <String>[];

  if (spec.flipHorizontal) {
    parts.add('hflip');
  }

  final turns = ((spec.rotationDegrees % 360) + 360) % 360 ~/ 90;
  if (turns == 1) {
    parts.add('transpose=1');
  } else if (turns == 2) {
    parts.add('transpose=1,transpose=1');
  } else if (turns == 3) {
    parts.add('transpose=2');
  }

  final ar = spec.aspectRatio;
  if (ar != null) {
    parts.add(
      "crop='min(iw,ih*${ar.toStringAsFixed(6)})':'min(ih,iw/${ar.toStringAsFixed(6)})'",
    );
  }

  if ((spec.zoom - 1.0).abs() > 0.01 ||
      spec.offsetX.abs() > 0.001 ||
      spec.offsetY.abs() > 0.001) {
    final z = spec.zoom.toStringAsFixed(4);
    final ox = spec.offsetX.toStringAsFixed(4);
    final oy = spec.offsetY.toStringAsFixed(4);
    parts.add(
      "crop='iw/$z':'ih/$z':'(iw-iw/$z)/2+($ox)*iw*0.12':'(ih-ih/$z)/2+($oy)*ih*0.12'",
    );
  }

  return parts.join(',');
}

/// Inserts clip crop/rotate filters before scale/pad/blur in a segment chain.
String prependClipCropToVideoFilter(
  String filter,
  ClipCropExportSpec spec,
) {
  final crop = ffmpegClipCropFilterChain(spec);
  if (crop.isEmpty) return filter;
  return '$crop,$filter';
}

/// Solves for the [VideoClip.cropOffsetX] value that centers a detected
/// face within the clip's existing aspect-ratio crop, at [zoom] — the
/// exact inverse of the offset term in [ffmpegClipCropFilterChain]
/// (`(iw-iw/z)/2+(ox)*iw*0.12`, applied AFTER the aspect crop, so `iw`
/// there is the aspect-cropped width, not the original frame's). Returns
/// 0 (centered, no-op) if [aspectRatio] is null/non-positive or the
/// aspect-cropped width/height can't be computed.
double computeAutoReframeOffsetX({
  required double faceCenterXPx,
  required double originalWidth,
  required double originalHeight,
  required double? aspectRatio,
  required double zoom,
}) {
  if (aspectRatio == null || aspectRatio <= 0) return 0;
  if (originalWidth <= 0 || originalHeight <= 0) return 0;

  // Same aspect-crop math as ffmpegClipCropFilterChain's first crop() —
  // centered on the original frame.
  final croppedWidth = originalWidth < originalHeight * aspectRatio
      ? originalWidth
      : originalHeight * aspectRatio;
  final cropLeftInOriginal = (originalWidth - croppedWidth) / 2;

  // Face position relative to that aspect-cropped frame (what the zoom/pan
  // crop step then operates on as its own `iw`).
  final faceCenterXInCropped = faceCenterXPx - cropLeftInOriginal;

  final z = zoom <= 0 ? 1.0 : zoom;
  final finalWidth = croppedWidth / z;
  // Valid pan range so the panned window stays inside the aspect-cropped
  // frame.
  final minCenter = finalWidth / 2;
  final maxCenter = croppedWidth - finalWidth / 2;
  final desiredCenter = faceCenterXInCropped.clamp(
    minCenter < maxCenter ? minCenter : maxCenter,
    minCenter < maxCenter ? maxCenter : minCenter,
  );

  if (croppedWidth <= 0) return 0;
  return (desiredCenter - croppedWidth / 2) / (croppedWidth * 0.12);
}

/// Same as [computeAutoReframeOffsetX] for the vertical crop pan.
double computeAutoReframeOffsetY({
  required double faceCenterYPx,
  required double originalWidth,
  required double originalHeight,
  required double? aspectRatio,
  required double zoom,
}) {
  if (aspectRatio == null || aspectRatio <= 0) return 0;
  if (originalWidth <= 0 || originalHeight <= 0) return 0;

  final croppedHeight = originalWidth / aspectRatio < originalHeight
      ? originalWidth / aspectRatio
      : originalHeight;
  final cropTopInOriginal = (originalHeight - croppedHeight) / 2;
  final faceCenterYInCropped = faceCenterYPx - cropTopInOriginal;

  final z = zoom <= 0 ? 1.0 : zoom;
  final finalHeight = croppedHeight / z;
  final minCenter = finalHeight / 2;
  final maxCenter = croppedHeight - finalHeight / 2;
  final desiredCenter = faceCenterYInCropped.clamp(
    minCenter < maxCenter ? minCenter : maxCenter,
    minCenter < maxCenter ? maxCenter : minCenter,
  );

  if (croppedHeight <= 0) return 0;
  return (desiredCenter - croppedHeight / 2) / (croppedHeight * 0.12);
}

/// PVE clockwise quarter turns (0…3).
int pveRotateTurnsFromDegrees(int degrees) =>
    (((degrees % 360) + 360) % 360) ~/ 90;

/// Integer crop rect in source pixels (for PVE [ExportTransform] when dimensions known).
({int x, int y, int width, int height})? computeSourceCropRect({
  required ClipCropExportSpec spec,
  required int sourceWidth,
  required int sourceHeight,
}) {
  if (spec.isIdentity || sourceWidth <= 0 || sourceHeight <= 0) {
    return null;
  }

  var cropW = sourceWidth.toDouble();
  var cropH = sourceHeight.toDouble();
  var cropX = 0.0;
  var cropY = 0.0;

  final ar = spec.aspectRatio;
  if (ar != null && ar > 0) {
    final sourceAr = sourceWidth / sourceHeight;
    if (sourceAr > ar) {
      cropH = sourceHeight.toDouble();
      cropW = cropH * ar;
      cropX = (sourceWidth - cropW) / 2;
      cropY = 0;
    } else {
      cropW = sourceWidth.toDouble();
      cropH = cropW / ar;
      cropX = 0;
      cropY = (sourceHeight - cropH) / 2;
    }
  }

  final centerX = cropX + cropW / 2;
  final centerY = cropY + cropH / 2;
  cropW = (cropW / spec.zoom).clamp(1, sourceWidth.toDouble());
  cropH = (cropH / spec.zoom).clamp(1, sourceHeight.toDouble());
  cropX = centerX - cropW / 2 + spec.offsetX * cropW * 0.25;
  cropY = centerY - cropH / 2 + spec.offsetY * cropH * 0.25;

  cropX = cropX.clamp(0, sourceWidth - cropW);
  cropY = cropY.clamp(0, sourceHeight - cropH);

  return (
    x: cropX.round(),
    y: cropY.round(),
    width: cropW.round(),
    height: cropH.round(),
  );
}
