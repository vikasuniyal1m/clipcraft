// PIP layout + PVE VideoComposition / FFmpeg overlay helpers.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:pro_video_editor/pro_video_editor.dart' as pve;

import '../../projects/models/editor_project.dart';
import '../../projects/models/pip_layer.dart';
import '../../projects/models/video_clip.dart';
import 'pve_render_mapper.dart' show mapClipCropToSegmentTransform;

/// Whether the project needs a multi-layer video composition.
///
/// True for video PIP **or** B-roll (`VideoClip.lane` > 0).
bool projectUsesPipComposition(EditorProject project) =>
    project.pipLayers.any((l) => !l.isImage) ||
    project.videoClips.any((c) => c.isBroll);

/// Pixel layout for one PIP window on the export / preview canvas.
class PipExportLayout {
  const PipExportLayout({
    required this.offset,
    required this.size,
  });

  final Offset offset;
  final Size size;

  double get x => offset.dx;
  double get y => offset.dy;
  double get width => size.width;
  double get height => size.height;
}

/// Centers a PIP box using Alignment-style [layer.x]/[layer.y] (−1…+1).
///
/// Default size ≈ 30% of the canvas short edge (× [PipLayer.scale]), matching
/// canvas aspect so a 9:16 project gets a tall PIP window.
PipExportLayout pipExportLayout({
  required PipLayer layer,
  required int outputWidth,
  required int outputHeight,
}) {
  final shortEdge = math.min(outputWidth, outputHeight).toDouble();
  final width = (shortEdge * 0.30 * layer.scale).clamp(48.0, shortEdge * 0.85);
  final height = width * outputHeight / outputWidth;
  final centerX = ((layer.x + 1) / 2) * outputWidth;
  final centerY = ((layer.y + 1) / 2) * outputHeight;
  return PipExportLayout(
    offset: Offset(centerX - width / 2, centerY - height / 2),
    size: Size(width, height),
  );
}

/// Builds a [pve.VideoComposition]: main track + one PIP layer per video [PipLayer].
///
/// Composition clips cannot use transitions or playbackSpeed (PVE assert).
/// Image PIPs are mapped separately as [pve.ImageLayer]s.
pve.VideoComposition buildPipVideoComposition({
  required EditorProject project,
  required int outputWidth,
  required int outputHeight,
  double? originalVolume,
}) {
  final mainClips = <pve.VideoSegment>[];
  for (final clip in project.videoClips) {
    if (clip.isBroll) continue;
    mainClips.add(
      _compositionMainSegment(
        clip,
        originalVolume,
        outputWidth: outputWidth,
        outputHeight: outputHeight,
      ),
    );
  }

  final layers = <pve.VideoLayer>[
    pve.VideoLayer(clips: mainClips),
  ];

  for (final clip in project.videoClips) {
    if (!clip.isBroll) continue;
    final mapped = mapBrollClipToVideoLayer(
      clip: clip,
      outputWidth: outputWidth,
      outputHeight: outputHeight,
    );
    if (mapped != null) layers.add(mapped);
  }

  for (final pip in project.pipLayers) {
    if (pip.isImage) continue;
    final mapped = mapPipLayerToVideoLayer(
      layer: pip,
      outputWidth: outputWidth,
      outputHeight: outputHeight,
    );
    if (mapped != null) layers.add(mapped);
  }

  return pve.VideoComposition(
    canvasSize: Size(outputWidth.toDouble(), outputHeight.toDouble()),
    layers: layers,
  );
}

/// Maps one video [PipLayer] to a floating [pve.VideoLayer], or null if invalid.
pve.VideoLayer? mapPipLayerToVideoLayer({
  required PipLayer layer,
  required int outputWidth,
  required int outputHeight,
}) {
  if (layer.isImage) return null;
  final visible = layer.visibleDurationMs;
  if (visible <= 0) return null;
  final path = layer.sourcePath.trim();
  if (path.isEmpty) return null;

  final sourceEnd = math.min(
    layer.trimStartMs + visible,
    layer.effectiveTrimEndMs,
  );
  if (sourceEnd <= layer.trimStartMs) return null;

  final layout = pipExportLayout(
    layer: layer,
    outputWidth: outputWidth,
    outputHeight: outputHeight,
  );

  return pve.VideoLayer(
    clips: [
      pve.VideoSegment(
        video: pve.EditorVideo.file(File(path)),
        startTime: Duration(milliseconds: layer.trimStartMs),
        endTime: Duration(milliseconds: sourceEnd),
        timelineStart: Duration(milliseconds: layer.timelineStartMs),
        volume: layer.muted ? 0.0 : 1.0,
      ),
    ],
    opacity: layer.opacity.clamp(0.0, 1.0),
    transform: pve.SegmentTransform(
      offset: layout.offset,
      size: layout.size,
      fit: pve.SegmentFit.cover,
    ),
  );
}

/// Maps a B-roll [VideoClip] (`lane` > 0) to a floating [pve.VideoLayer].
pve.VideoLayer? mapBrollClipToVideoLayer({
  required VideoClip clip,
  required int outputWidth,
  required int outputHeight,
}) {
  if (!clip.isBroll) return null;
  final visible = clip.visibleDurationMs;
  if (visible <= 0) return null;
  final path = clip.exportSourcePath.trim();
  if (path.isEmpty || !File(path).existsSync()) return null;

  final sample = clip.transformAt(0);
  final shortEdge = math.min(outputWidth, outputHeight).toDouble();
  final width =
      (shortEdge * 0.30 * sample.scale).clamp(48.0, shortEdge * 0.95);
  final height = width * outputHeight / outputWidth;
  final centerX = ((sample.x + 1) / 2) * outputWidth;
  final centerY = ((sample.y + 1) / 2) * outputHeight;

  return pve.VideoLayer(
    clips: [
      pve.VideoSegment(
        video: pve.EditorVideo.file(File(path)),
        startTime: Duration(milliseconds: clip.trimStartMs),
        endTime: Duration(milliseconds: clip.effectiveTrimEndMs),
        timelineStart: Duration(milliseconds: clip.timelineStartMs),
        volume: 0.0,
      ),
    ],
    opacity: sample.opacity.clamp(0.0, 1.0),
    transform: pve.SegmentTransform(
      offset: Offset(centerX - width / 2, centerY - height / 2),
      size: Size(width, height),
      fit: pve.SegmentFit.cover,
    ),
  );
}

/// Maps one image [PipLayer] to a [pve.ImageLayer], or null if invalid.
pve.ImageLayer? mapPipLayerToImageLayer({
  required PipLayer layer,
  required int outputWidth,
  required int outputHeight,
}) {
  if (!layer.isImage) return null;
  final visible = layer.visibleDurationMs;
  if (visible <= 0) return null;
  final path = layer.sourcePath.trim();
  if (path.isEmpty || !File(path).existsSync()) return null;

  final layout = pipExportLayout(
    layer: layer,
    outputWidth: outputWidth,
    outputHeight: outputHeight,
  );

  return pve.ImageLayer(
    image: pve.EditorLayerImage.file(path),
    startTime: Duration(milliseconds: layer.timelineStartMs),
    endTime: Duration(milliseconds: layer.timelineEndMs),
    offset: layout.offset,
    size: layout.size,
    rotation: layer.rotation * math.pi / 180,
    loop: false,
  );
}

pve.VideoSegment _compositionMainSegment(
  VideoClip clip,
  double? originalVolume, {
  required int outputWidth,
  required int outputHeight,
}) {
  return pve.VideoSegment(
    video: pve.EditorVideo.file(File(clip.exportSourcePath)),
    startTime: Duration(milliseconds: clip.trimStartMs),
    endTime: Duration(milliseconds: clip.effectiveTrimEndMs),
    timelineStart: Duration(milliseconds: clip.timelineStartMs),
    volume: originalVolume,
    // Fills the canvas (cover, zoom/pan applied) instead of stretching.
    transform: mapClipCropToSegmentTransform(
      clip: clip,
      outputWidth: outputWidth,
      outputHeight: outputHeight,
    ),
    // Transitions + playbackSpeed unsupported inside VideoComposition.
  );
}

/// Whether [layer] should be visible at [timelineMs].
bool pipVisibleAtTimeline({
  required PipLayer layer,
  required int timelineMs,
}) {
  return timelineMs >= layer.timelineStartMs &&
      timelineMs < layer.timelineEndMs;
}

/// Source-media time (ms) for [layer] at project [timelineMs].
int pipSourceMsAtTimeline({
  required PipLayer layer,
  required int timelineMs,
}) {
  final offset = timelineMs - layer.timelineStartMs;
  final source = layer.trimStartMs + offset;
  return source.clamp(layer.trimStartMs, layer.effectiveTrimEndMs);
}
