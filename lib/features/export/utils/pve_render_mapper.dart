// Maps [EditorProject] timeline → pro_video_editor render models.

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:pro_video_editor/pro_video_editor.dart' as pve;

import '../../projects/models/canvas_preset.dart';
import '../../projects/models/clip_transition.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../../projects/models/video_clip.dart';
import '../../editor/models/caption_word.dart';
import '../../editor/utils/speed_curve.dart';
import '../models/export_settings.dart';
import 'clip_crop_export_mapper.dart';
import 'curves_export.dart';
import 'export_honesty.dart';
import 'pip_export_mapper.dart';
import 'pve_audio_mix_mapper.dart';
import 'pve_color_filter_mapper.dart';
import 'text_layer_rasterizer.dart';
import 'visual_effect_export_mapper.dart';

/// Visual effects that PVE natively approximates via blur.
const Set<String> _kPveSupportedVisualEffects = {'blur', 'glass', 'soft_blur'};

/// Returns true when [project] uses any feature that PVE cannot render
/// faithfully (LUTs, HSL bands, non-blur visual effects, chroma key, tone
/// curves, clip keyframes/opacity, canvas zoom/pan, PiP combined with
/// composition-unsafe clip transforms, or multi-clip rotation/flip) and must
/// route to FFmpeg.
bool projectNeedsFfmpegExport(EditorProject project) {
  if (projectHasCubeLut(project)) return true;

  final vfx = project.look.visualEffect?.trim();
  if (vfx != null &&
      vfx.isNotEmpty &&
      vfx != 'none' &&
      !_kPveSupportedVisualEffects.contains(vfx)) {
    return true;
  }

  final canvas = project.canvas;
  if (canvas.contentScale != 0 ||
      canvas.contentOffsetX.abs() > 0.001 ||
      canvas.contentOffsetY.abs() > 0.001) {
    return true;
  }

  final mainClips = <VideoClip>[];
  for (final clip in project.videoClips) {
    if (clip.chromaKey.isActive) return true;
    if (clip.hasActiveSmoothSlowMo) return true;
    if (clip.stabilize) return true;
    if (ClipTransitionType.needsFfmpeg(clip.transitionType)) return true;
    if (clip.speedCurve.isNotEmpty &&
        clip.speedCurve != 'none' &&
        clip.speedCurve != SpeedCurveId.none) {
      return true;
    }
    if (ffmpegCurvesFilter(clip.filter.curvePoints) != null) return true;
    if (!clip.filter.hslBands.isIdentity) return true;
    if (clip.keyframes.isNotEmpty ||
        clip.opacity < 0.999 ||
        clip.mask.isActive) {
      return true;
    }
    if (!clip.isBroll) mainClips.add(clip);
  }

  // PVE's ExportTransform only applies rotation/flip to a single clip.
  if (mainClips.length > 1 &&
      mainClips.any((c) => c.rotation % 360 != 0 || c.flipHorizontal)) {
    return true;
  }

  // PVE's layered composition path drops transitions, speed, reverse,
  // rotation, and flip on main clips.
  if (projectUsesPipComposition(project) &&
      !_projectIsCompositionSafe(mainClips)) {
    return true;
  }

  // Pose / body motion paths need FFmpeg drawtext/overlay exprs — PVE is static.
  for (final layer in project.textLayers) {
    if (layer.motionTrackPoints.isNotEmpty) return true;
  }
  for (final layer in project.stickerLayers) {
    if (layer.motionTrackPoints.isNotEmpty) return true;
  }

  // ML person cutout / magic erase bakes are FFmpeg-side.
  for (final clip in project.videoClips) {
    if (clip.personCutout || clip.magicErase) return true;
  }

  return false;
}

/// Whether native PVE render is supported on this OS.
bool isPveExportSupported() {
  return Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
}

/// Human-readable engine id for logs / tests.
String exportEngineId() => isPveExportSupported() ? 'pve' : 'ffmpeg';

/// Target encode bitrate for [width]×[height] at [fps].
///
/// Scales from an ~8 Mbps 1080p30 baseline so 4K / 60 fps are not capped soft.
int pveBitrateFor(int width, int height, int fps) {
  final pixels = math.max(1, width * height);
  final fpsFactor = math.max(24, fps) / 30.0;
  final bitrate =
      (pixels / (1920.0 * 1080.0) * 8e6 * fpsFactor).round();
  return bitrate.clamp(4 * 1000 * 1000, 45 * 1000 * 1000);
}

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
  int? overlayWidth,
  int? overlayHeight,
}) async {
  final clips = [
    for (final clip in project.videoClips)
      if (!clip.isBroll) clip,
  ];
  if (clips.isEmpty) {
    throw ArgumentError('videoClips must not be empty');
  }

  // Default 1080 + unedited: keep source frame (old behavior).
  // 720 / 4K always use the picker size so resolution choice actually applies.
  final requested = settings.resolution.outputSize(project.canvas);
  final (outW, outH) =
      _isUneditedLayout(project) &&
              settings.resolution == ExportResolution.p1080
          ? await _sourceFrameSize(clips.first, requested)
          : requested;
  final replaceOriginal =
      workDir != null && projectNeedsOriginalAudioBake(project);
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

  // Composition overlays sit on the output canvas. Single-track overlays are
  // placed in the source clip frame before scaling to outputSize.
  final usesComposition =
      projectUsesPipComposition(project) || _projectIsCompositionSafe(clips);
  final layerW = (!usesComposition && overlayWidth != null && overlayWidth > 0)
      ? overlayWidth
      : outW;
  final layerH = (!usesComposition && overlayHeight != null && overlayHeight > 0)
      ? overlayHeight
      : outH;

  final imageLayers = await mapOverlayImageLayers(
    project: project,
    outputWidth: layerW,
    outputHeight: layerH,
    previewCanvasSize: settings.previewCanvasSize,
  );

  final colorFilters = mapProjectColorFilters(project);
  final blur = mapPreviewLookToPveBlur(project.look);
  final transform = buildPveExportTransform(
    project: project,
    outputWidth: outW,
    outputHeight: outH,
  );

  // Video segments ignore SegmentTransform and never get the canvas layout, so
  // the layered composition is used whenever it can carry the project. It fits
  // every clip onto the exact output canvas. Transitions, speed, reverse,
  // rotation and flip only exist on the single-track path.
  if (usesComposition) {
    return pve.VideoRenderData(
      id: id,
      composition: buildPipVideoComposition(
        project: project,
        outputWidth: outW,
        outputHeight: outH,
        originalVolume: originalVolume,
      ),
      qualityConfig: pve.VideoQualityConfig.custom(
        bitrate: pveBitrateFor(outW, outH, settings.fps),
        resolution: Size(outW.toDouble(), outH.toDouble()),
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
    // Exact output canvas: the clip is letterboxed and centred on it. Without
    // this the native side keeps the source size and ignores the transform.
    qualityConfig: pve.VideoQualityConfig.custom(
      bitrate: pveBitrateFor(outW, outH, settings.fps),
      resolution: Size(outW.toDouble(), outH.toDouble()),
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

/// Whether the project has no layout edits (fit preset, no canvas zoom/pan,
/// no crop, overlays or transitions), so the export may match the source frame.
/// Explicit canvas presets (9:16, 1:1, 4:5, 16:9, …) always honor their chosen
/// aspect ratio.
bool _isUneditedLayout(EditorProject project) {
  if (project.videoClips.isEmpty) return false;
  if (project.canvas.preset != CanvasPreset.fit ||
      project.canvas.contentScale != 0 ||
      project.canvas.contentOffsetX.abs() > 0.001 ||
      project.canvas.contentOffsetY.abs() > 0.001) {
    return false;
  }
  if (project.stickerLayers.isNotEmpty ||
      project.textLayers.isNotEmpty ||
      project.pipLayers.isNotEmpty) {
    return false;
  }
  if (!_projectIsCompositionSafe(project.videoClips)) return false;
  return project.videoClips
      .every((clip) => clipCropExportSpec(clip).isIdentity);
}

/// The first clip's own frame size (rotation applied), even-numbered for the
/// encoder. Falls back to [fallback] when the metadata cannot be read.
Future<(int, int)> _sourceFrameSize(
  VideoClip clip,
  (int, int) fallback,
) async {
  try {
    final meta = await pve.ProVideoEditor.instance.getMetadata(
      pve.EditorVideo.file(File(clip.exportSourcePath)),
    );
    final w = meta.resolution.width.round();
    final h = meta.resolution.height.round();
    if (w <= 0 || h <= 0) return fallback;
    return (w.isEven ? w : w - 1, h.isEven ? h : h - 1);
  } catch (_) {
    return fallback;
  }
}

/// Whether every clip can be exported through the layered composition, which
/// lacks transitions, speed ramps, reverse, rotation and flip.
bool _projectIsCompositionSafe(List<VideoClip> clips) {
  for (var i = 0; i < clips.length; i++) {
    final clip = clips[i];
    final isLast = i == clips.length - 1;
    if (!isLast && clip.hasExportTransition) return false;
    if (clip.reversed) return false;
    if ((videoClipAverageSpeed(clip) - 1.0).abs() >= 0.01) return false;
    if (clip.rotation % 360 != 0 || clip.flipHorizontal) return false;
  }
  return true;
}

/// Output transform: single-clip rotation / flip bake. Zoom and pan are not
/// set here: scale would block the exact output canvas, and the composition
/// segment box already applies them.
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
  );
}

/// Stickers + text (+ emoji) + image PIPs in [EditorProject.resolvedOverlayStack] order.
Future<List<pve.ImageLayer>> mapOverlayImageLayers({
  required EditorProject project,
  required int outputWidth,
  required int outputHeight,
  Size? previewCanvasSize,
}) async {
  final space = OverlaySpace.from(
    previewCanvasSize,
    outputWidth: outputWidth,
    outputHeight: outputHeight,
  );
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
        space: space,
      );
      if (mapped != null) result.add(mapped);
      continue;
    }
    final text = textsById[id];
    if (text != null) {
      final mapped = await mapTextLayerToImageLayers(
        layer: text,
        outputWidth: outputWidth,
        outputHeight: outputHeight,
        canvasWidth: project.canvas.width,
        canvasHeight: project.canvas.height,
        space: space,
      );
      result.addAll(mapped);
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
  OverlaySpace? space,
}) async {
  final startMs = layer.timelineStartMs;
  final endMs = layer.timelineEndMs;
  if (endMs <= startMs) return null;

  // Rasters carry a 2x pixel ratio; place by their displayed size, centred on
  // the same point the editor preview centres the sticker on.
  StickerExportLayout place(double displayW, double displayH) {
    if (space == null) {
      return _centeredLayout(
        x: layer.x,
        y: layer.y,
        displayWidth: displayW,
        displayHeight: displayH,
        outputWidth: outputWidth,
        outputHeight: outputHeight,
        rotationDeg: layer.rotation,
      );
    }
    final centerX = outputWidth / 2 +
        layer.x * (outputWidth - kPreviewStickerBoxSize * space.kx) / 2;
    final centerY = outputHeight / 2 +
        layer.y * (outputHeight - kPreviewStickerBoxSize * space.ky) / 2;
    return StickerExportLayout(
      offset: Offset(centerX - displayW / 2, centerY - displayH / 2),
      size: Size(displayW, displayH),
      rotationRad: layer.rotation * math.pi / 180.0,
    );
  }

  if (layer.isEmoji) {
    final raster = await rasterizeEmojiSticker(
      layer: layer,
      outputWidth: outputWidth,
      outputHeight: outputHeight,
      previewScale: space?.k,
    );
    if (raster == null) return null;
    final layout = place(raster.width / 2.0, raster.height / 2.0);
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

  if (layer.isLottie) {
    // Fallback when Lottie-to-GIF baking failed: still export a crisp frame
    // instead of silently dropping the sticker.
    final raster = await rasterizeLottieSticker(
      layer: layer,
      outputWidth: outputWidth,
      outputHeight: outputHeight,
      previewScale: space?.k,
    );
    if (raster == null) return null;
    final layout = place(raster.width / 2.0, raster.height / 2.0);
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
      previewScale: space?.k,
    );
    if (raster != null) {
      final layout = place(raster.width / 2.0, raster.height / 2.0);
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

  late final StickerExportLayout layout;
  if (space == null) {
    layout = stickerExportLayout(
      layer: layer,
      outputWidth: outputWidth,
      outputHeight: outputHeight,
    );
  } else {
    // The editor fits the image inside a square box; keep its aspect ratio so
    // non-square GIFs are not stretched.
    final longEdge = kPreviewStickerImageSize * space.k * layer.scale;
    final aspect = await _probeImageAspect(path) ?? 1.0;
    layout = place(
      aspect >= 1 ? longEdge : longEdge * aspect,
      aspect >= 1 ? longEdge / aspect : longEdge,
    );
  }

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
///
/// Karaoke captions emit one image segment per word boundary so the active
/// word highlight matches preview playback.
Future<pve.ImageLayer?> mapTextLayerToImageLayer({
  required TextLayer layer,
  required int outputWidth,
  required int outputHeight,
  required int canvasWidth,
  required int canvasHeight,
  OverlaySpace? space,
}) async {
  final layers = await mapTextLayerToImageLayers(
    layer: layer,
    outputWidth: outputWidth,
    outputHeight: outputHeight,
    canvasWidth: canvasWidth,
    canvasHeight: canvasHeight,
    space: space,
  );
  return layers.isEmpty ? null : layers.first;
}

/// Maps a [TextLayer] to one or more timed PNG overlays (karaoke-aware).
Future<List<pve.ImageLayer>> mapTextLayerToImageLayers({
  required TextLayer layer,
  required int outputWidth,
  required int outputHeight,
  required int canvasWidth,
  required int canvasHeight,
  OverlaySpace? space,
}) async {
  final startMs = layer.timelineStartMs + layer.trimStartMs;
  final endMs = layer.timelineStartMs + layer.effectiveTrimEndMs;
  if (endMs <= startMs) return const [];

  const pixelRatio = 2.0;
  final animations = mapTextLayerAnimations(layer);

  Future<pve.ImageLayer?> buildSegment({
    required int segmentStartMs,
    required int segmentEndMs,
    int? activeWordIndex,
  }) async {
    if (segmentEndMs <= segmentStartMs) return null;
    final raster = await rasterizeTextLayer(
      layer: layer,
      outputWidth: outputWidth,
      outputHeight: outputHeight,
      canvasWidth: canvasWidth,
      canvasHeight: canvasHeight,
      pixelRatio: pixelRatio,
      previewScale: space?.k,
      activeWordIndex: activeWordIndex,
    );
    if (raster == null) return null;

    final displayW = raster.width / pixelRatio;
    final displayH = raster.height / pixelRatio;
    final StickerExportLayout layout;
    if (space == null) {
      layout = _centeredLayout(
        x: layer.x,
        y: layer.y,
        displayWidth: displayW,
        displayHeight: displayH,
        outputWidth: outputWidth,
        outputHeight: outputHeight,
        rotationDeg: layer.rotation,
      );
    } else {
      // The editor aligns the unscaled text box inside the canvas, then scales
      // it about its left / centre / right edge. Mirror that exactly.
      final scale = layer.scale <= 0 ? 1.0 : layer.scale;
      final unscaledW = displayW / scale;
      final unscaledH = displayH / scale;
      final anchorX = outputWidth / 2 + layer.x * (outputWidth - unscaledW) / 2;
      final centerX = switch (layer.alignment) {
        'left' => anchorX + displayW / 2,
        'right' => anchorX - displayW / 2,
        _ => anchorX,
      };
      final centerY =
          outputHeight / 2 + layer.y * (outputHeight - unscaledH) / 2;
      layout = StickerExportLayout(
        offset: Offset(centerX - displayW / 2, centerY - displayH / 2),
        size: Size(displayW, displayH),
        rotationRad: layer.rotation * math.pi / 180.0,
      );
    }

    return pve.ImageLayer(
      image: pve.EditorLayerImage.memory(raster.pngBytes),
      startTime: Duration(milliseconds: segmentStartMs),
      endTime: Duration(milliseconds: segmentEndMs),
      offset: layout.offset,
      size: layout.size,
      rotation: layout.rotationRad,
      loop: false,
      // Only the first karaoke segment keeps in-animations so text doesn't
      // re-fade on every word change.
      animations: segmentStartMs == startMs ? animations : const [],
    );
  }

  if (!layer.hasKaraokeWords) {
    final single = await buildSegment(
      segmentStartMs: startMs,
      segmentEndMs: endMs,
    );
    return single == null ? const [] : [single];
  }

  final edges = <int>{startMs, endMs};
  for (final word in layer.words) {
    if (word.startMs > startMs && word.startMs < endMs) {
      edges.add(word.startMs);
    }
    if (word.endMs > startMs && word.endMs < endMs) {
      edges.add(word.endMs);
    }
  }
  final sorted = edges.toList()..sort();
  final result = <pve.ImageLayer>[];
  for (var i = 0; i < sorted.length - 1; i++) {
    final t0 = sorted[i];
    final t1 = sorted[i + 1];
    final active = karaokeActiveWordIndex(layer.words, t0);
    final segment = await buildSegment(
      segmentStartMs: t0,
      segmentEndMs: t1,
      activeWordIndex: active,
    );
    if (segment != null) result.add(segment);
  }
  return result;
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

/// Converts editor-preview overlay units (logical px) to export pixels.
class OverlaySpace {
  /// Creates an [OverlaySpace] from per-axis output-px-per-preview-px ratios.
  const OverlaySpace({required this.kx, required this.ky});

  /// Builds the space from the live [preview] canvas, falling back to a
  /// typical 360dp-wide phone canvas of the output's aspect ratio.
  factory OverlaySpace.from(
    Size? preview, {
    required int outputWidth,
    required int outputHeight,
  }) {
    final usable = preview != null && preview.width > 0 && preview.height > 0;
    final width = usable ? preview.width : 360.0;
    final height = usable ? preview.height : 360.0 * outputHeight / outputWidth;
    return OverlaySpace(kx: outputWidth / width, ky: outputHeight / height);
  }

  /// Output px per preview px, horizontally.
  final double kx;

  /// Output px per preview px, vertically.
  final double ky;

  /// Uniform size ratio (the preview scales sizes by width).
  double get k => kx;
}

final Map<String, double?> _imageAspectCache = {};

/// Width / height of a local or remote GIF/PNG read from its header, or null
/// when unknown (other formats, offline, timeout).
Future<double?> _probeImageAspect(String path) async {
  if (_imageAspectCache.containsKey(path)) return _imageAspectCache[path];
  double? aspect;
  try {
    Uint8List? head;
    if (path.startsWith('http://') || path.startsWith('https://')) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 3);
      try {
        final request = await client
            .getUrl(Uri.parse(path))
            .timeout(const Duration(seconds: 3));
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-255');
        final response = await request.close().timeout(
              const Duration(seconds: 3),
            );
        final bytes = <int>[];
        await for (final chunk in response) {
          bytes.addAll(chunk);
          if (bytes.length >= 32) break;
        }
        head = Uint8List.fromList(bytes);
      } finally {
        client.close(force: true);
      }
    } else {
      final file = File(path);
      if (file.existsSync()) {
        final raf = await file.open();
        try {
          head = await raf.read(32);
        } finally {
          await raf.close();
        }
      }
    }
    if (head != null) aspect = _aspectFromHeader(head);
  } catch (_) {
    aspect = null;
  }
  _imageAspectCache[path] = aspect;
  return aspect;
}

double? _aspectFromHeader(Uint8List b) {
  int w;
  int h;
  if (b.length >= 10 && b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) {
    w = b[6] | (b[7] << 8);
    h = b[8] | (b[9] << 8);
  } else if (b.length >= 24 && b[0] == 0x89 && b[1] == 0x50) {
    w = (b[16] << 24) | (b[17] << 16) | (b[18] << 8) | b[19];
    h = (b[20] << 24) | (b[21] << 16) | (b[22] << 8) | b[23];
  } else {
    return null;
  }
  return (w > 0 && h > 0) ? w / h : null;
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

/// Always pins the clip to the output canvas. Without an explicit size PVE
/// leaves the source at native size in the top-left corner (black frame).
///
/// Mirrors the FFmpeg crop in `ffmpegClipCropFilterChain`: zoom `z` shows
/// `1/z` of the source, so the source box is `outW*z x outH*z`, centred on
/// the canvas and shifted by the pan (0.12 * offset * box size).
pve.SegmentTransform mapClipCropToSegmentTransform({
  required VideoClip clip,
  required int outputWidth,
  required int outputHeight,
}) {
  final spec = clipCropExportSpec(clip);
  final boxW = outputWidth * spec.zoom;
  final boxH = outputHeight * spec.zoom;
  final panX = spec.offsetX * 0.12 * boxW;
  final panY = spec.offsetY * 0.12 * boxH;
  // Uncropped clips show the whole video, letterboxed. Zoom/pan fills the box.
  final cropped = clipHasZoomPanCrop(clip);
  return pve.SegmentTransform(
    offset: Offset(
      (outputWidth - boxW) / 2 - panX,
      (outputHeight - boxH) / 2 - panY,
    ),
    size: Size(boxW, boxH),
    fit: cropped ? pve.SegmentFit.cover : pve.SegmentFit.contain,
  );
}

/// Whether [clip] is zoomed or panned.
bool clipHasZoomPanCrop(VideoClip clip) {
  final spec = clipCropExportSpec(clip);
  return (spec.zoom - 1.0).abs() > 0.01 ||
      spec.offsetX.abs() > 0.001 ||
      spec.offsetY.abs() > 0.001;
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
    video: pve.EditorVideo.file(File(clip.exportSourcePath)),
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
