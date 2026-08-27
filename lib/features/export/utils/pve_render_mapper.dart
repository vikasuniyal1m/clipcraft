// Maps [EditorProject] timeline → pro_video_editor render models.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:pro_video_editor/pro_video_editor.dart' as pve;

import '../../projects/models/clip_transition.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../../projects/models/video_clip.dart';
import '../../editor/utils/speed_curve.dart';
import '../models/export_settings.dart';
import 'clip_crop_export_mapper.dart';
import 'pip_export_mapper.dart';
import 'pve_audio_mix_mapper.dart';
import 'pve_color_filter_mapper.dart';
import 'text_layer_rasterizer.dart';
import 'visual_effect_export_mapper.dart';

/// Whether native PVE render is supported on this OS.
bool isPveExportSupported() {
  return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
}

/// Human-readable engine id for logs / tests.
String exportEngineId() => isPveExportSupported() ? 'pve' : 'ffmpeg';

/// Builds [pve.VideoRenderData] for the project timeline.
///
/// Includes: trim, concat, transitions, clip speed, crop/rotate, color grade,
/// blur FX, timeline audio mix, image/GIF stickers, rasterized text + emoji,
/// and PIP via [pve.VideoComposition] when [EditorProject.pipLayers] is set.
///
/// When PIP is present, transitions and clip playbackSpeed are omitted on the
/// main track (PVE composition limitation).
Future<pve.VideoRenderData> buildPveRenderData({
  required EditorProject project,
  required ExportSettings settings,
  String? id,
  Directory? workDir,
}) async {
  final clips = project.videoClips;
  if (clips.isEmpty) {
    throw ArgumentError('videoClips must not be empty');
  }

  final (outW, outH) = settings.resolution.outputSize(project.canvas);
  final replaceOriginal = workDir != null &&
      project.originalAudioDenoise &&
      project.originalPlaybackVolume > 0.001;
  final originalVolume = pveOriginalSegmentVolume(
    project,
    replaceOriginal: replaceOriginal,
  );
  final enableAudio = pveEnableOriginalAudio(
    project,
    replaceOriginal: replaceOriginal,
  );
  final audioTracks = await mapProjectAudioTracks(
    project,
    workDir: workDir,
  );

  final imageLayers = await mapOverlayImageLayers(
    project: project,
    outputWidth: outW,
    outputHeight: outH,
  );

  final colorFilters = mapProjectColorFilters(project);
  final blur = mapPreviewLookToPveBlur(project.look);
  final transform = buildPveExportTransform(
    project: project,
    outputWidth: outW,
    outputHeight: outH,
  );

  if (projectUsesPipComposition(project)) {
    return pve.VideoRenderData(
      id: id,
      composition: buildPipVideoComposition(
        project: project,
        outputWidth: outW,
        outputHeight: outH,
        originalVolume: originalVolume,
      ),
      imageLayers: imageLayers.isEmpty ? null : imageLayers,
      colorFilters: colorFilters,
      blur: blur,
      audioTracks: audioTracks,
      enableAudio: enableAudio,
      outputFormat: pve.VideoOutputFormat.mp4,
      transform: transform,
      maxFrameRate: settings.fps,
      shouldOptimizeForNetworkUse: true,
    );
  }

  final segments = <pve.VideoSegment>[];

  for (var i = 0; i < clips.length; i++) {
    final clip = clips[i];
    final isLast = i == clips.length - 1;
    final next = isLast ? null : clips[i + 1];
    segments.add(
      _mapSegment(
        clip: clip,
        next: next,
        attachTransition: !isLast,
        outputWidth: outW,
        outputHeight: outH,
        originalVolume: originalVolume,
      ),
    );
  }

  return pve.VideoRenderData(
    id: id,
    videoSegments: segments,
    imageLayers: imageLayers.isEmpty ? null : imageLayers,
    colorFilters: colorFilters,
    blur: blur,
    audioTracks: audioTracks,
    enableAudio: enableAudio,
    outputFormat: pve.VideoOutputFormat.mp4,
    transform: transform,
    maxFrameRate: settings.fps,
    shouldOptimizeForNetworkUse: true,
  );
}

/// Output transform: canvas size + single-clip crop / rotation bake.
pve.ExportTransform buildPveExportTransform({
  required EditorProject project,
  required int outputWidth,
  required int outputHeight,
}) {
  final base = pve.ExportTransform(width: outputWidth, height: outputHeight);
  if (project.videoClips.length != 1) return base;

  final spec = clipCropExportSpec(project.videoClips.first);
  if (spec.isIdentity) return base;

  return pve.ExportTransform(
    width: outputWidth,
    height: outputHeight,
    rotateTurns: pveRotateTurnsFromDegrees(spec.rotationDegrees),
    flipX: spec.flipHorizontal,
    scaleX: spec.zoom,
    scaleY: spec.zoom,
    x: (spec.offsetX * outputWidth * 0.12).round(),
    y: (spec.offsetY * outputHeight * 0.12).round(),
  );
}

/// Stickers + text (+ emoji) + image PIPs in [EditorProject.resolvedOverlayStack] order.
Future<List<pve.ImageLayer>> mapOverlayImageLayers({
  required EditorProject project,
  required int outputWidth,
  required int outputHeight,
}) async {
  final stickersById = {
    for (final layer in project.stickerLayers) layer.id: layer,
  };
  final textsById = {
    for (final layer in project.textLayers) layer.id: layer,
  };
  final pipsById = {
    for (final layer in project.pipLayers) layer.id: layer,
  };

  final orderedIds = <String>[
    ...project.resolvedOverlayStack,
  ];
  for (final layer in project.stickerLayers) {
    if (!orderedIds.contains(layer.id)) orderedIds.add(layer.id);
  }
  for (final layer in project.textLayers) {
    if (!orderedIds.contains(layer.id)) orderedIds.add(layer.id);
  }
  for (final layer in project.pipLayers) {
    if (layer.isImage && !orderedIds.contains(layer.id)) {
      orderedIds.add(layer.id);
    }
  }

  final result = <pve.ImageLayer>[];
  for (final id in orderedIds) {
    final sticker = stickersById[id];
    if (sticker != null) {
      final mapped = await mapStickerLayerToImageLayer(
        layer: sticker,
        outputWidth: outputWidth,
        outputHeight: outputHeight,
      );
      if (mapped != null) result.add(mapped);
      continue;
    }
    final text = textsById[id];
    if (text != null) {
      final mapped = await mapTextLayerToImageLayer(
        layer: text,
        outputWidth: outputWidth,
        outputHeight: outputHeight,
        canvasWidth: project.canvas.width,
        canvasHeight: project.canvas.height,
      );
      if (mapped != null) result.add(mapped);
      continue;
    }
    final pip = pipsById[id];
    if (pip != null && pip.isImage) {
      final mapped = mapPipLayerToImageLayer(
        layer: pip,
        outputWidth: outputWidth,
        outputHeight: outputHeight,
      );
      if (mapped != null) result.add(mapped);
    }
  }
  return result;
}

/// Maps one sticker (file/GIF/emoji) to [pve.ImageLayer].
Future<pve.ImageLayer?> mapStickerLayerToImageLayer({
  required StickerLayer layer,
  required int outputWidth,
  required int outputHeight,
}) async {
  final startMs = layer.timelineStartMs;
  final endMs = layer.timelineEndMs;
  if (endMs <= startMs) return null;

  if (layer.isEmoji) {
    final raster = await rasterizeEmojiSticker(
      layer: layer,
      outputWidth: outputWidth,
      outputHeight: outputHeight,
    );
    if (raster == null) return null;
    final layout = _centeredLayout(
      x: layer.x,
      y: layer.y,
      displayWidth: raster.width / 2.0,
      displayHeight: raster.height / 2.0,
      outputWidth: outputWidth,
      outputHeight: outputHeight,
      rotationDeg: layer.rotation,
    );
    return pve.ImageLayer(
      image: pve.EditorLayerImage.memory(raster.pngBytes),
      startTime: Duration(milliseconds: startMs),
      endTime: Duration(milliseconds: endMs),
      offset: layout.offset,
      size: layout.size,
      rotation: layout.rotationRad,
      loop: false,
      animations: mapStickerLayerAnimations(layer),
    );
  }

  final path = layer.sourcePath?.trim();
  if (path == null || path.isEmpty) return null;

  // Static images: bake opacity into a PNG for accurate export.
  if (!layer.isGif && !layer.isAnimated) {
    final raster = await rasterizeImageSticker(
      layer: layer,
      outputWidth: outputWidth,
      outputHeight: outputHeight,
    );
    if (raster != null) {
      final layout = _centeredLayout(
        x: layer.x,
        y: layer.y,
        displayWidth: raster.width / 2.0,
        displayHeight: raster.height / 2.0,
        outputWidth: outputWidth,
        outputHeight: outputHeight,
        rotationDeg: layer.rotation,
      );
      return pve.ImageLayer(
        image: pve.EditorLayerImage.memory(raster.pngBytes),
        startTime: Duration(milliseconds: startMs),
        endTime: Duration(milliseconds: endMs),
        offset: layout.offset,
        size: layout.size,
        rotation: layout.rotationRad,
        loop: false,
        animations: mapStickerLayerAnimations(layer),
      );
    }
  }

  final image = _editorLayerImageForPath(path);
  if (image == null) return null;

  final layout = stickerExportLayout(
    layer: layer,
    outputWidth: outputWidth,
    outputHeight: outputHeight,
  );

  return pve.ImageLayer(
    image: image,
    startTime: Duration(milliseconds: startMs),
    endTime: Duration(milliseconds: endMs),
    offset: layout.offset,
    size: layout.size,
    rotation: layout.rotationRad,
    loop: layer.isGif || layer.isAnimated,
    animations: mapStickerLayerAnimations(layer),
  );
}

/// Maps one [TextLayer] by rasterizing it to PNG.
Future<pve.ImageLayer?> mapTextLayerToImageLayer({
  required TextLayer layer,
  required int outputWidth,
  required int outputHeight,
  required int canvasWidth,
  required int canvasHeight,
}) async {
  final startMs = layer.timelineStartMs + layer.trimStartMs;
  final endMs = layer.timelineStartMs + layer.effectiveTrimEndMs;
  if (endMs <= startMs) return null;

  const pixelRatio = 2.0;
  final raster = await rasterizeTextLayer(
    layer: layer,
    outputWidth: outputWidth,
    outputHeight: outputHeight,
    canvasWidth: canvasWidth,
    canvasHeight: canvasHeight,
    pixelRatio: pixelRatio,
  );
  if (raster == null) return null;

  final layout = _centeredLayout(
    x: layer.x,
    y: layer.y,
    displayWidth: raster.width / pixelRatio,
    displayHeight: raster.height / pixelRatio,
    outputWidth: outputWidth,
    outputHeight: outputHeight,
    rotationDeg: layer.rotation,
  );

  return pve.ImageLayer(
    image: pve.EditorLayerImage.memory(raster.pngBytes),
    startTime: Duration(milliseconds: startMs),
    endTime: Duration(milliseconds: endMs),
    offset: layout.offset,
    size: layout.size,
    rotation: layout.rotationRad,
    loop: false,
    animations: mapTextLayerAnimations(layer),
  );
}

/// Maps InShot-style in/out/loop animations onto PVE [pve.LayerAnimation]s.
List<pve.LayerAnimation> mapOverlayLayerAnimations({
  required String inAnimation,
  required int inAnimationDurationMs,
  required String outAnimation,
  required int outAnimationDurationMs,
  required String loopAnimation,
  required int loopAnimationDurationMs,
  String legacyAnimationType = 'none',
  int legacyAnimationDurationMs = 500,
}) {
  final animations = <pve.LayerAnimation>[];

  final inMapped = _mapInOutAnimation(
    name: inAnimation == 'none' ? legacyAnimationType : inAnimation,
    durationMs: inAnimation == 'none'
        ? legacyAnimationDurationMs
        : inAnimationDurationMs,
    phase: pve.AnimationPhase.animateIn,
  );
  if (inMapped != null) animations.add(inMapped);

  final outMapped = _mapInOutAnimation(
    name: outAnimation,
    durationMs: outAnimationDurationMs,
    phase: pve.AnimationPhase.animateOut,
  );
  if (outMapped != null) animations.add(outMapped);

  final loopMapped = _mapLoopAnimation(
    name: loopAnimation,
    durationMs: loopAnimationDurationMs,
  );
  if (loopMapped != null) animations.add(loopMapped);

  return animations;
}

/// Maps text layer animations onto PVE [pve.LayerAnimation]s.
List<pve.LayerAnimation> mapTextLayerAnimations(TextLayer layer) {
  return mapOverlayLayerAnimations(
    inAnimation: layer.inAnimation,
    inAnimationDurationMs: layer.inAnimationDurationMs,
    outAnimation: layer.outAnimation,
    outAnimationDurationMs: layer.outAnimationDurationMs,
    loopAnimation: layer.loopAnimation,
    loopAnimationDurationMs: layer.loopAnimationDurationMs,
    legacyAnimationType: layer.animationType,
    legacyAnimationDurationMs: layer.animationDurationMs,
  );
}

/// Maps sticker layer animations onto PVE [pve.LayerAnimation]s.
List<pve.LayerAnimation> mapStickerLayerAnimations(StickerLayer layer) {
  return mapOverlayLayerAnimations(
    inAnimation: layer.inAnimation,
    inAnimationDurationMs: layer.inAnimationDurationMs,
    outAnimation: layer.outAnimation,
    outAnimationDurationMs: layer.outAnimationDurationMs,
    loopAnimation: layer.loopAnimation,
    loopAnimationDurationMs: layer.loopAnimationDurationMs,
  );
}

pve.LayerAnimation? _mapLoopAnimation({
  required String name,
  required int durationMs,
}) {
  if (name == 'none' || durationMs < 40) return null;
  final duration = Duration(milliseconds: durationMs.clamp(40, 5000));

  return switch (name) {
    'pulse' => pve.LayerAnimation(
        type: pve.LayerAnimationType.scale,
        phase: pve.AnimationPhase.animateInOut,
        duration: duration,
        curve: pve.AnimationCurve.easeInOut,
        scaleFrom: 0.88,
      ),
    'bounce' => pve.LayerAnimation(
        type: pve.LayerAnimationType.scale,
        phase: pve.AnimationPhase.animateInOut,
        duration: duration,
        curve: pve.AnimationCurve.bounceInOut,
        scaleFrom: 0.92,
      ),
    'shake' => pve.LayerAnimation(
        type: pve.LayerAnimationType.slide,
        phase: pve.AnimationPhase.animateInOut,
        duration: duration,
        curve: pve.AnimationCurve.easeInOut,
        slideDirection: pve.SlideDirection.left,
      ),
    _ => null,
  };
}

pve.LayerAnimation? _mapInOutAnimation({
  required String name,
  required int durationMs,
  required pve.AnimationPhase phase,
}) {
  if (name == 'none' || durationMs < 40) return null;
  final duration = Duration(milliseconds: durationMs.clamp(40, 5000));

  return switch (name) {
    'fade' => pve.LayerAnimation(
        type: pve.LayerAnimationType.fade,
        phase: phase,
        duration: duration,
        curve: pve.AnimationCurve.easeInOut,
      ),
    'zoom' || 'pop' || 'scale' => pve.LayerAnimation(
        type: pve.LayerAnimationType.scale,
        phase: phase,
        duration: duration,
        curve: name == 'pop'
            ? pve.AnimationCurve.easeOutCubic
            : pve.AnimationCurve.easeInOut,
        scaleFrom: name == 'pop' ? 0.5 : 0.0,
      ),
    'slide' || 'slideLeft' => pve.LayerAnimation(
        type: pve.LayerAnimationType.slide,
        phase: phase,
        duration: duration,
        curve: pve.AnimationCurve.easeOutCubic,
        slideDirection: pve.SlideDirection.left,
      ),
    'slideRight' => pve.LayerAnimation(
        type: pve.LayerAnimationType.slide,
        phase: phase,
        duration: duration,
        curve: pve.AnimationCurve.easeOutCubic,
        slideDirection: pve.SlideDirection.right,
      ),
    'slideUp' => pve.LayerAnimation(
        type: pve.LayerAnimationType.slide,
        phase: phase,
        duration: duration,
        curve: pve.AnimationCurve.easeOutCubic,
        slideDirection: pve.SlideDirection.top,
      ),
    'slideDown' => pve.LayerAnimation(
        type: pve.LayerAnimationType.slide,
        phase: phase,
        duration: duration,
        curve: pve.AnimationCurve.easeOutCubic,
        slideDirection: pve.SlideDirection.bottom,
      ),
    _ => pve.LayerAnimation(
        type: pve.LayerAnimationType.fade,
        phase: phase,
        duration: duration,
        curve: pve.AnimationCurve.easeInOut,
      ),
  };
}

/// Sync sticker layout helper (image/GIF path).
StickerExportLayout stickerExportLayout({
  required StickerLayer layer,
  required int outputWidth,
  required int outputHeight,
}) {
  final shortEdge = math.min(outputWidth, outputHeight).toDouble();
  final base = shortEdge * 0.15;
  final display = (base * layer.scale).clamp(8.0, shortEdge.toDouble());
  return _centeredLayout(
    x: layer.x,
    y: layer.y,
    displayWidth: display,
    displayHeight: display,
    outputWidth: outputWidth,
    outputHeight: outputHeight,
    rotationDeg: layer.rotation,
  );
}

StickerExportLayout _centeredLayout({
  required double x,
  required double y,
  required double displayWidth,
  required double displayHeight,
  required int outputWidth,
  required int outputHeight,
  required int rotationDeg,
}) {
  final centerX = ((x + 1) / 2) * outputWidth;
  final centerY = ((y + 1) / 2) * outputHeight;
  return StickerExportLayout(
    offset: Offset(centerX - displayWidth / 2, centerY - displayHeight / 2),
    size: Size(displayWidth, displayHeight),
    rotationRad: rotationDeg * math.pi / 180.0,
  );
}

/// Layout numbers for one overlay on the export canvas.
class StickerExportLayout {
  const StickerExportLayout({
    required this.offset,
    required this.size,
    required this.rotationRad,
  });

  final Offset offset;
  final Size size;
  final double rotationRad;
}

/// Back-compat alias used by older sticker-only callers/tests.
Future<List<pve.ImageLayer>> mapStickerLayersToImageLayers({
  required EditorProject project,
  required int outputWidth,
  required int outputHeight,
}) {
  return mapOverlayImageLayers(
    project: project,
    outputWidth: outputWidth,
    outputHeight: outputHeight,
  );
}

pve.EditorLayerImage? _editorLayerImageForPath(String path) {
  final lower = path.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    return pve.EditorLayerImage.network(path);
  }
  if (File(path).existsSync()) {
    return pve.EditorLayerImage.file(path);
  }
  if (path.contains('/') || path.contains(r'\')) {
    return pve.EditorLayerImage.file(path);
  }
  return null;
}

pve.SegmentTransform? mapClipCropToSegmentTransform({
  required VideoClip clip,
  required int outputWidth,
  required int outputHeight,
}) {
  final spec = clipCropExportSpec(clip);
  if (spec.isIdentity) return null;

  final panX = spec.offsetX * outputWidth * 0.12;
  final panY = spec.offsetY * outputHeight * 0.12;
  return pve.SegmentTransform(
    offset: Offset(-panX, -panY),
    size: Size(
      outputWidth / spec.zoom,
      outputHeight / spec.zoom,
    ),
    fit: pve.SegmentFit.cover,
  );
}

pve.VideoSegment _mapSegment({
  required VideoClip clip,
  required VideoClip? next,
  required bool attachTransition,
  required int outputWidth,
  required int outputHeight,
  double? originalVolume,
}) {
  pve.ClipTransition? transition;
  if (attachTransition && next != null && clip.hasExportTransition) {
    final durationMs = clampTransitionDurationMs(
      requestedMs: clip.transitionDurationMs,
      outgoingVisibleMs: clip.visibleDurationMs,
      incomingVisibleMs: next.visibleDurationMs,
    );
    final type = _mapTransitionType(clip.transitionType);
    if (type != null && durationMs >= 80) {
      transition = pve.ClipTransition(
        type: type,
        duration: Duration(milliseconds: durationMs),
        curve: pve.AnimationCurve.easeInOut,
        direction: pve.ClipTransitionDirection.left,
      );
    }
  }

  final avgSpeed = videoClipAverageSpeed(clip);
  return pve.VideoSegment(
    video: pve.EditorVideo.file(File(clip.sourcePath)),
    startTime: Duration(milliseconds: clip.trimStartMs),
    endTime: Duration(milliseconds: clip.effectiveTrimEndMs),
    volume: originalVolume,
    playbackSpeed: (avgSpeed - 1.0).abs() < 0.01 ? null : avgSpeed,
    reverseVideo: clip.reversed,
    transition: transition,
    transform: mapClipCropToSegmentTransform(
      clip: clip,
      outputWidth: outputWidth,
      outputHeight: outputHeight,
    ),
  );
}

pve.ClipTransitionType? _mapTransitionType(String? type) {
  return switch (type) {
    ClipTransitionType.dissolve => pve.ClipTransitionType.dissolve,
    ClipTransitionType.fadeToBlack => pve.ClipTransitionType.fadeToBlack,
    ClipTransitionType.fadeToWhite => pve.ClipTransitionType.fadeToWhite,
    ClipTransitionType.slide => pve.ClipTransitionType.slide,
    ClipTransitionType.push => pve.ClipTransitionType.push,
    ClipTransitionType.wipe => pve.ClipTransitionType.wipe,
    _ => null,
  };
}

/// Exposes transition mapping for unit tests without constructing File videos.
pve.ClipTransitionType? mapClipTransitionTypeForTest(String? type) =>
    _mapTransitionType(type);
