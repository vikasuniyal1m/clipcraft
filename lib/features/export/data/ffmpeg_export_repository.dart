// FFmpeg export adapter — trim, scale, concat clips to MP4.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:ffmpeg_kit_flutter_new/statistics.dart';
import 'package:path/path.dart' as p;
import 'package:sentry_flutter/sentry_flutter.dart';

import '../../../core/api/api_result.dart';
import '../../../core/services/cache_cleanup_service.dart';
import '../../projects/models/audio_track.dart';
import '../../projects/models/clip_transition.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/models/pip_layer.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../../projects/models/video_clip.dart';
import '../../editor/utils/reverse_clip_bake.dart';
import '../../editor/utils/speed_curve.dart';
import '../../editor/utils/stabilize_clip_bake.dart';
import '../models/export_settings.dart';
import '../utils/audio_fx.dart';
import '../utils/beauty_export.dart';
import '../utils/chroma_key_export.dart';
import '../utils/clip_crop_export_mapper.dart';
import '../utils/clip_mask_export.dart';
import '../utils/clip_speed_export.dart';
import '../utils/curves_export.dart';
import '../utils/export_cleanup.dart';
import '../utils/ffmpeg_color_matrix_export.dart';
import '../utils/hsl_bands_export.dart';
import '../utils/motion_track_export.dart';
import '../utils/move_animation_export.dart';
import '../utils/pip_export_mapper.dart';
import '../utils/pve_color_filter_mapper.dart';
import '../utils/sticker_overlay_export.dart';
import '../utils/timeline_audio_mix.dart';
import '../utils/visual_effect_export_mapper.dart';
import '../utils/watermark_export.dart';
import '../../projects/models/preview_look.dart';
import '../../editor/models/filter_catalog.dart';
import 'i_export_repository.dart';

/// FFmpeg-backed export implementation (V1 engine from blueprint).
///
/// Supports animated GIF / image stickers via a late overlay pass (same idea
/// as PIP). Emoji stickers stay on the per-clip drawtext path.
class FfmpegExportRepository implements IExportRepository {
  FFmpegSession? _activeSession;
  bool _cancelRequested = false;

  @override
  Future<void> cancelActiveExport() async {
    _cancelRequested = true;
    final session = _activeSession;
    if (session != null) {
      await session.cancel();
    }
    await FFmpegKit.cancel();
  }

  @override
  Future<Result<String>> exportProject({
    required EditorProject project,
    required ExportSettings settings,
    void Function(ExportProgress progress)? onProgress,
  }) async {
    if (project.videoClips.isEmpty) {
      return const Failure(
        message: 'Import at least one video before exporting.',
        code: 'NO_CLIPS',
      );
    }

    _cancelRequested = false;
    onProgress?.call(
      const ExportProgress(progress: 0.02, stage: 'Preparing export…'),
    );

    try {
      final workDir = await _createWorkDir(project.id);
      final (outW, outH) = settings.resolution.outputSize(project.canvas);

      final segmentPaths = <String>[];
      final clipCount = project.videoClips.length;

      for (var i = 0; i < clipCount; i++) {
        if (_cancelRequested) {
          return const Failure(
            message: 'Export cancelled.',
            code: 'CANCELLED',
          );
        }

        final clip = project.videoClips[i];
        final segmentPath = p.join(workDir.path, 'segment_$i.mp4');
        onProgress?.call(
          ExportProgress(
            progress: 0.05 + (0.7 * i / clipCount),
            stage: 'Processing clip ${i + 1} of $clipCount…',
          ),
        );

        final segmentResult = await _renderClipSegment(
          clip: clip,
          outputPath: segmentPath,
          workDir: workDir,
          outputWidth: outW,
          outputHeight: outH,
          look: clip.filter.toPreviewLook(
            filterPresetName:
                FilterCatalog.presetNameForId(clip.filter.filterId),
            visualEffect: project.look.visualEffect,
          ),
          fps: settings.fps,
          textLayers: project.textLayers,
          stickerLayers: project.stickerLayers,
          overlayStack: project.resolvedOverlayStack,
          onProgress: (local) {
            final base = 0.05 + (0.7 * (i + local) / clipCount);
            onProgress?.call(
              ExportProgress(
                progress: base.clamp(0.0, 0.85),
                stage: 'Processing clip ${i + 1} of $clipCount…',
              ),
            );
          },
        );

        switch (segmentResult) {
          case Failure(:final message, :final code):
            return Failure(message: message, code: code);
          case Success(:final data):
            segmentPaths.add(data);
        }
      }

      onProgress?.call(
        const ExportProgress(progress: 0.88, stage: 'Merging clips…'),
      );

      final outputPath = p.join(
        workDir.path,
        'export_${DateTime.now().millisecondsSinceEpoch}.mp4',
      );

      final mergeResult = await _mergeSegments(
        segmentPaths: segmentPaths,
        clips: project.videoClips,
        outputPath: outputPath,
      );

      switch (mergeResult) {
        case Failure(:final message, :final code):
          return Failure(message: message, code: code);
        case Success():
          break;
      }

      onProgress?.call(
        const ExportProgress(progress: 0.94, stage: 'Mixing audio…'),
      );

      final mixedPath = p.join(workDir.path, 'export_mixed.mp4');
      final mixResult = await _mixTimelineAudio(
        videoPath: outputPath,
        outputPath: mixedPath,
        tracks: project.audioTracks,
        originalVolume: project.originalPlaybackVolume,
        originalDenoise: project.originalAudioDenoise,
        originalVoiceEnhance: project.originalAudioVoiceEnhance,
        originalPitchSemitones: project.originalAudioPitchSemitones,
        originalVoiceEffect: project.originalAudioVoiceEffect,
        videoEndMs: videoTimelineEndMs(project.videoClips),
        autoDuck: project.autoDuckMusic,
      );
      switch (mixResult) {
        case Failure(:final message, :final code):
          return Failure(message: message, code: code);
        case Success(:final data):
          var currentPath = data;

          final mediaStickers = mediaOverlayStickers(project.stickerLayers);
          if (mediaStickers.isNotEmpty) {
            onProgress?.call(
              const ExportProgress(
                progress: 0.96,
                stage: 'Adding stickers…',
              ),
            );
            final stickerOut = p.join(workDir.path, 'export_stickers.mp4');
            final stickerResult = await _overlayMediaStickers(
              videoPath: currentPath,
              outputPath: stickerOut,
              layers: mediaStickers,
              workDir: workDir,
              outputWidth: outW,
              outputHeight: outH,
              fps: settings.fps,
            );
            switch (stickerResult) {
              case Failure(:final message, :final code):
                return Failure(message: message, code: code);
              case Success(:final data):
                currentPath = data;
            }
          }

          if (project.pipLayers.isNotEmpty) {
            onProgress?.call(
              const ExportProgress(progress: 0.97, stage: 'Adding PIP…'),
            );
            final pipOut = p.join(workDir.path, 'export_pip.mp4');
            final pipResult = await _overlayPipLayers(
              videoPath: currentPath,
              outputPath: pipOut,
              layers: project.pipLayers,
              outputWidth: outW,
              outputHeight: outH,
              fps: settings.fps,
            );
            switch (pipResult) {
              case Failure(:final message, :final code):
                return Failure(message: message, code: code);
              case Success(:final data):
                currentPath = data;
            }
          }

          if (settings.watermarkEnabled) {
            onProgress?.call(
              const ExportProgress(progress: 0.985, stage: 'Watermark…'),
            );
            final wmOut = p.join(workDir.path, 'export_watermark.mp4');
            final wmResult = await _burnWatermark(
              videoPath: currentPath,
              outputPath: wmOut,
              text: settings.watermarkText,
            );
            switch (wmResult) {
              case Failure(:final message, :final code):
                return Failure(message: message, code: code);
              case Success(:final data):
                currentPath = data;
            }
          }

          onProgress?.call(
            const ExportProgress(progress: 1, stage: 'Export complete'),
          );
          return Success(currentPath);
      }
    } catch (error, stack) {
      unawaited(Sentry.captureException(error, stackTrace: stack));
      return const Failure(
        message: 'Export failed. Please try again.',
        code: 'EXPORT_FAILED',
      );
    } finally {
      _activeSession = null;
      _cancelRequested = false;
    }
  }

  Future<Result<String>> _renderClipSegment({
    required VideoClip clip,
    required String outputPath,
    required Directory workDir,
    required int outputWidth,
    required int outputHeight,
    required PreviewLook look,
    required int fps,
    required List<TextLayer> textLayers,
    required List<StickerLayer> stickerLayers,
    required List<String> overlayStack,
    void Function(double localProgress)? onProgress,
  }) async {
    // Privacy Blur / Person cutout / Stabilize prefer baked caches.
    final input = clip.exportSourcePath;
    if (!File(input).existsSync()) {
      return const Failure(
        message: 'A source video file is missing.',
        code: 'SOURCE_MISSING',
      );
    }

    // Person cutout / magic erase bakes are already the trim window as 0…span.
    final startSec = _seconds(
      (clip.playsPersonCutoutBake || clip.playsMagicEraseBake)
          ? 0
          : clip.trimStartMs,
    );
    final sourceDurationSec = _seconds(clip.trimmedSourceDurationMs);
    // Speed curves use piecewise setpts; audio still uses average atempo.
    final speed = videoClipAverageSpeed(clip);

    var textFilter = buildFfmpegScalePadBlurFilter(
      width: outputWidth,
      height: outputHeight,
      look: look,
      durationSec: clip.trimmedSourceDurationMs / 1000,
    );
    // Key before scale/pad so the padded background is not keyed along with
    // the frame, and prepend crop after so the key sees the cropped frame.
    textFilter = prependClipChromaKeyFilter(textFilter, clip.chromaKey);
    textFilter = prependClipCropToVideoFilter(
      textFilter,
      clipCropExportSpec(clip),
    );
    // Live deshake only when stabilize is on but the bake is missing.
    if (clip.stabilize && !clip.hasActiveStabilize) {
      textFilter = appendVideoStabilizeFilter(
        textFilter,
        stabilize: true,
        level: StabilizeLevelX.fromName(clip.stabilizeLevel),
      );
    }
    textFilter = appendClipMaskFilter(textFilter, clip);
    // Reverse before speed so export matches InShot (reverse content, then rate).
    textFilter = appendVideoReverseFilter(
      textFilter,
      reversed: clip.reversed,
    );
    textFilter = appendVideoClipSpeedFilter(
      textFilter,
      clip,
      smoothSlowMo: clip.hasActiveSmoothSlowMo,
    );
    final overlayFilters = <String>[];
    final textById = {for (final layer in textLayers) layer.id: layer};
    final stickerById = {for (final layer in stickerLayers) layer.id: layer};
    for (final id in overlayStack) {
      final textLayer = textById[id];
      if (textLayer != null) {
        final fragment = _buildTextFilter(textLayer, clip);
        if (fragment != null) overlayFilters.add(fragment);
        continue;
      }
      final stickerLayer = stickerById[id];
      if (stickerLayer != null) {
        final fragment = _buildStickerFilter(stickerLayer, clip);
        if (fragment != null) overlayFilters.add(fragment);
      }
    }
    if (overlayFilters.isNotEmpty) {
      textFilter = '$textFilter,${overlayFilters.join(',')}';
    }

    // Bake per-clip filter + adjustments (same matrix as Flutter preview).
    textFilter = appendFfmpegColorMatrixFilter(
      textFilter,
      exportColorMatrixForClipFilter(clip.filter),
    );
    // .cube LUT (preview cannot ColorFilter a 3D LUT — applied on export).
    textFilter = appendFfmpegLut3dFilter(textFilter, clip.filter.lutPath);
    // Per-color HSL bands → generated .cube (preview only approximates).
    final hslCube = await writeHslBandsCubeFile(
      bands: clip.filter.hslBands,
      workDir: workDir,
      clipId: clip.id,
    );
    textFilter = appendHslBandsLut3dFilter(textFilter, hslCube);
    // Exact tone curve (preview only approximates this via the matrix above).
    final curveFx = ffmpegCurvesFilter(clip.filter.curvePoints);
    if (curveFx != null) {
      textFilter = '$textFilter,$curveFx';
    }
    final beautyFx = ffmpegBeautyFilter(clip.filter.beauty);
    if (beautyFx != null) {
      textFilter = '$textFilter,$beautyFx';
    }

    final speedAf = buildClipSpeedAudioFilter(speed);
    final reverseAf = buildClipReverseAudioFilter(reversed: clip.reversed);
    final audioFilter = [
      ?reverseAf,
      ?speedAf,
    ].join(',');
    final audioFilterOrNull = audioFilter.isEmpty ? null : audioFilter;

    final commandPrefix = <String>[
      '-y',
      '-ss',
      startSec,
      '-i',
      _quote(input),
      '-t',
      sourceDurationSec,
      '-vf',
      textFilter,
      if (audioFilterOrNull != null) ...['-af', audioFilterOrNull],
      '-r',
      '$fps',
    ];
    final commandSuffix = <String>[
      '-c:a',
      'aac',
      '-b:a',
      '192k',
      '-movflags',
      '+faststart',
      _quote(outputPath),
    ];

    switch (await _runVideoEncodeWithFallback(
      prefixArgs: commandPrefix,
      suffixArgs: commandSuffix,
      crf: 20,
      expectedDurationMs: math.max(1, clip.visibleDurationMs),
      onProgress: onProgress,
    )) {
      case Failure(:final message, :final code):
        return Failure(message: message, code: code);
      case Success():
        break;
    }
    if (!File(outputPath).existsSync()) {
      return const Failure(
        message: 'Could not render a clip segment.',
        code: 'SEGMENT_FAILED',
      );
    }
    return Success(outputPath);
  }

  /// Burns a corner watermark onto [videoPath].
  Future<Result<String>> _burnWatermark({
    required String videoPath,
    required String outputPath,
    required String text,
  }) async {
    final font = resolveSystemFontPath(emoji: false);
    final vf = ffmpegWatermarkFilter(
      enabled: true,
      text: text,
      fontFile: font,
    );
    if (vf == null) return Success(videoPath);
    final command = [
      '-y',
      '-i',
      _quote(videoPath),
      '-vf',
      vf,
      '-c:v',
      'libx264',
      '-preset',
      'veryfast',
      '-crf',
      '20',
      '-c:a',
      'copy',
      '-movflags',
      '+faststart',
      _quote(outputPath),
    ].join(' ');
    final run = await _runFfmpeg(command: command);
    switch (run) {
      case Failure(:final message, :final code):
        return Failure(message: message, code: code);
      case Success():
        break;
    }
    if (!File(outputPath).existsSync()) {
      return const Failure(
        message: 'Could not apply watermark.',
        code: 'WATERMARK_FAILED',
      );
    }
    return Success(outputPath);
  }

  /// Resolves a platform-safe font file path for FFmpeg `drawtext`, or `null`
  /// when no candidate exists on disk (allowing FFmpeg to fall back to default).
  static String? resolveSystemFontPath({required bool emoji}) {
    final candidates = Platform.isAndroid
        ? (emoji
            ? const [
                '/system/fonts/NotoColorEmoji.ttf',
                '/system/fonts/Roboto-Regular.ttf',
              ]
            : const [
                '/system/fonts/Roboto-Regular.ttf',
                '/system/fonts/NotoSans-Regular.ttf',
                '/system/fonts/DroidSans.ttf',
              ])
        : Platform.isWindows
            ? (emoji
                ? const ['C:/Windows/Fonts/seguiemj.ttf', 'C:/Windows/Fonts/arial.ttf']
                : const ['C:/Windows/Fonts/arial.ttf'])
            : Platform.isLinux
                ? const ['/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf']
                : (emoji
                    ? const [
                        '/System/Library/Fonts/Apple Color Emoji.ttc',
                        '/System/Library/Fonts/Helvetica.ttc',
                      ]
                    : const [
                        '/System/Library/Fonts/Helvetica.ttc',
                        '/System/Library/Fonts/SFNS.ttf',
                      ]);
    for (final path in candidates) {
      if (File(path).existsSync()) return path;
    }
    return null;
  }

  /// Builds a `drawtext` `:alpha='...'` expression scoped strictly to the text
  /// layer (never fading the underlying video stream).
  static String buildDrawtextAlphaExpr({
    required double baseOpacity,
    required String inAnimation,
    required int inAnimationDurationMs,
    required String outAnimation,
    required int outAnimationDurationMs,
    required double startSec,
    required double endSec,
  }) {
    final op = baseOpacity.clamp(0.0, 1.0);
    final opStr = op.toStringAsFixed(3);
    final span = math.max(0.05, endSec - startSec);
    final factors = <String>[];

    if (inAnimation == 'fade' && inAnimationDurationMs > 0) {
      final inDur = (inAnimationDurationMs / 1000.0).clamp(0.05, span);
      final inEnd = startSec + inDur;
      factors.add(
        "if(lt(t,${inEnd.toStringAsFixed(3)}),max(0,(t-${startSec.toStringAsFixed(3)})/${inDur.toStringAsFixed(3)}),1)",
      );
    }
    if (outAnimation == 'fade' && outAnimationDurationMs > 0) {
      final outDur = (outAnimationDurationMs / 1000.0).clamp(0.05, span);
      final outStart = math.max(startSec, endSec - outDur);
      factors.add(
        "if(gt(t,${outStart.toStringAsFixed(3)}),max(0,(${endSec.toStringAsFixed(3)}-t)/${outDur.toStringAsFixed(3)}),1)",
      );
    }

    if (factors.isEmpty) {
      return op < 0.999 ? ":alpha='$opStr'" : '';
    }
    final expr = op < 0.999
        ? '$opStr*${factors.join('*')}'
        : factors.join('*');
    return ":alpha='$expr'";
  }

  String? _buildTextFilter(TextLayer layer, VideoClip clip) {
    // Timeline start is already post-trim; use visibleDurationMs to avoid
    // double-shifting trimmed text layers.
    final clipTimelineStart = clip.timelineStartMs;
    final clipTimelineEnd = clip.timelineStartMs + clip.visibleDurationMs;
    final layerStart = layer.timelineStartMs;
    final layerEnd = layer.timelineStartMs + layer.visibleDurationMs;

    // Check if text layer overlaps with this clip
    if (layerEnd <= clipTimelineStart || layerStart >= clipTimelineEnd) {
      return null;
    }

    // Calculate position (convert normalized -1 to 1 to percentage)
    final xPercent = (layer.x + 1) / 2 * 100;
    final yPercent = (layer.y + 1) / 2 * 100;

    // Build drawtext filter (matching preview fill, background pill, stroke,
    // shadow, and layer scale).
    final fontColor = formatFfmpegColor(layer.color) ?? '0xFFFFFF';
    final fontSize = (layer.fontSize * layer.scale).round().clamp(8, 256);
    final text = layer.text.replaceAll("'", "'\\''").replaceAll(':', '\\:');

    // Calculate enable expression for timing (clamped within the clip span).
    final clampedStartMs = math.max(layerStart, clipTimelineStart);
    final clampedEndMs = math.min(layerEnd, clipTimelineEnd);
    final startTime = (clampedStartMs - clipTimelineStart) / 1000.0;
    final endTime = math.max(startTime + 0.05, (clampedEndMs - clipTimelineStart) / 1000.0);
    final enable = "between(t,${startTime.toStringAsFixed(3)},${endTime.toStringAsFixed(3)})";

    final trackedXy = layer.motionTrackPoints.isEmpty
        ? null
        : buildMotionTrackedDrawtextXy(
            points: layer.motionTrackPoints,
            baseX: layer.x,
            baseY: layer.y,
            clipTimelineStartMs: clipTimelineStart,
          );
    final animatedPos = buildAnimatedDrawtextPosition(
      baseXPercent: xPercent,
      baseYPercent: yPercent,
      baseFontSize: fontSize,
      inAnimation: layer.inAnimation,
      inAnimationDurationMs: layer.inAnimationDurationMs,
      outAnimation: layer.outAnimation,
      outAnimationDurationMs: layer.outAnimationDurationMs,
      clipLocalStartSec: startTime,
      clipLocalEndSec: endTime,
    );
    final x = trackedXy?.x ?? animatedPos.x;
    final y = trackedXy?.y ?? animatedPos.y;
    final fontSizeExpr = animatedPos.fontSizeExpr;

    final fontPath = resolveSystemFontPath(emoji: false);
    final fontParam = fontPath == null ? '' : ":fontfile='$fontPath'";
    final alphaParam = buildDrawtextAlphaExpr(
      baseOpacity: layer.opacity,
      inAnimation: layer.inAnimation,
      inAnimationDurationMs: layer.inAnimationDurationMs,
      outAnimation: layer.outAnimation,
      outAnimationDurationMs: layer.outAnimationDurationMs,
      startSec: startTime,
      endSec: endTime,
    );

    final bgColor = formatFfmpegColor(layer.backgroundColor);
    final boxParam = bgColor == null
        ? ''
        : ':box=1:boxcolor=$bgColor:boxborderw=10';

    final strokeColor = layer.strokeWidth > 0
        ? formatFfmpegColor(layer.strokeColor)
        : null;
    final strokeParam = strokeColor == null
        ? ''
        : ':borderw=${layer.strokeWidth}:bordercolor=$strokeColor';

    final shadowColor = layer.shadowEnabled
        ? formatFfmpegColor(
            layer.shadowColor,
            opacityMultiplier: layer.shadowOpacity,
          )
        : null;
    final shadowParam = shadowColor == null
        ? ''
        : ':shadowcolor=$shadowColor:shadowx=0:shadowy=2';

    final fontSizeParam = fontSizeExpr ?? '$fontSize';
    return "drawtext=text='$text'$fontParam:fontsize=$fontSizeParam:fontcolor=$fontColor$boxParam$strokeParam$shadowParam:x=$x:y=$y:enable='$enable'$alphaParam";
  }

  /// Converts `#RRGGBB` or `#AARRGGBB` into FFmpeg's `0xRRGGBB@alpha` format.
  /// Returns `null` when fully transparent (alpha == 0).
  static String? formatFfmpegColor(
    String hex, {
    double opacityMultiplier = 1.0,
  }) {
    final raw = hex.trim().replaceFirst('#', '');
    if (raw.length == 8) {
      final a = int.tryParse(raw.substring(0, 2), radix: 16);
      final rgb = raw.substring(2);
      if (a == null) return null;
      final alpha = (a / 255.0) * opacityMultiplier.clamp(0.0, 1.0);
      if (alpha <= 0.001) return null;
      if (alpha >= 0.999) return '0x$rgb';
      return '0x$rgb@${alpha.toStringAsFixed(2)}';
    }
    if (raw.length == 6) {
      final alpha = opacityMultiplier.clamp(0.0, 1.0);
      if (alpha <= 0.001) return null;
      if (alpha >= 0.999) return '0x$raw';
      return '0x$raw@${alpha.toStringAsFixed(2)}';
    }
    return null;
  }

  String? _buildStickerFilter(StickerLayer layer, VideoClip clip) {
    // GIF / image stickers are composited in [_overlayMediaStickers].
    if (!layer.isEmoji) return null;
    final clipTimelineStart = clip.timelineStartMs;
    final clipTimelineEnd = clip.timelineStartMs + clip.visibleDurationMs;
    final layerStart = layer.timelineStartMs;
    final layerEnd = layer.timelineStartMs + layer.visibleDurationMs;
    if (layerEnd <= clipTimelineStart || layerStart >= clipTimelineEnd) {
      return null;
    }
    final xPercent = (layer.x + 1) / 2 * 100;
    final yPercent = (layer.y + 1) / 2 * 100;
    final startTime = math.max(0.0, (layerStart - clipTimelineStart) / 1000.0);
    final endTime = math.max(startTime + 0.05, (layerEnd - clipTimelineStart) / 1000.0);
    final enable = "between(t,${startTime.toStringAsFixed(3)},${endTime.toStringAsFixed(3)})";

    final fontPath = resolveSystemFontPath(emoji: true);
    final fontParam = fontPath == null ? '' : ":fontfile='$fontPath'";
    final alphaParam = buildDrawtextAlphaExpr(
      baseOpacity: layer.opacity,
      inAnimation: layer.inAnimation,
      inAnimationDurationMs: layer.inAnimationDurationMs,
      outAnimation: layer.outAnimation,
      outAnimationDurationMs: layer.outAnimationDurationMs,
      startSec: startTime,
      endSec: endTime,
    );
    final glyph = (layer.glyph == null || layer.glyph!.isEmpty)
        ? '*'
        : layer.glyph!.replaceAll("'", "'\\''").replaceAll(':', '\\:');
    final fontSize = (48 * layer.scale).round().clamp(16, 200);

    final trackedXy = layer.motionTrackPoints.isEmpty
        ? null
        : buildMotionTrackedDrawtextXy(
            points: layer.motionTrackPoints,
            baseX: layer.x,
            baseY: layer.y,
            clipTimelineStartMs: clipTimelineStart,
          );
    final animatedPos = buildAnimatedDrawtextPosition(
      baseXPercent: xPercent,
      baseYPercent: yPercent,
      baseFontSize: fontSize,
      inAnimation: layer.inAnimation,
      inAnimationDurationMs: layer.inAnimationDurationMs,
      outAnimation: layer.outAnimation,
      outAnimationDurationMs: layer.outAnimationDurationMs,
      clipLocalStartSec: startTime,
      clipLocalEndSec: endTime,
    );
    final x = trackedXy?.x ?? animatedPos.x;
    final y = trackedXy?.y ?? animatedPos.y;
    final fontSizeParam = animatedPos.fontSizeExpr ?? '$fontSize';
    return "drawtext=text='$glyph'$fontParam:fontsize=$fontSizeParam:fontcolor=FFFFFF:x=$x:y=$y:enable='$enable'$alphaParam";
  }

  Future<Result<void>> _mergeSegments({
    required List<String> segmentPaths,
    required List<VideoClip> clips,
    required String outputPath,
  }) async {
    if (segmentPaths.length == 1) {
      await File(segmentPaths.first).copy(outputPath);
      return const Success<void>(null);
    }

    final pairCount = segmentPaths.length - 1;
    final needsXfade = clips.length >= segmentPaths.length &&
        List.generate(pairCount, (i) => clips[i].hasExportTransition)
            .any((has) => has);

    if (!needsXfade) {
      return _concatCopy(segmentPaths: segmentPaths, outputPath: outputPath);
    }

    var currentPath = segmentPaths.first;
    var currentDurationMs = clips.first.visibleDurationMs;
    for (var i = 1; i < segmentPaths.length; i++) {
      if (_cancelRequested) {
        return const Failure(message: 'Export cancelled.', code: 'CANCELLED');
      }
      final stepPath = p.join(
        p.dirname(outputPath),
        'xfade_${i - 1}.mp4',
      );
      final outgoing = clips[i - 1];
      final incoming = clips[i];
      final xfade = xfadeNameForType(outgoing.transitionType);
      final durationMs = clampTransitionDurationMs(
        requestedMs: outgoing.transitionDurationMs,
        outgoingVisibleMs: currentDurationMs,
        incomingVisibleMs: incoming.visibleDurationMs,
      );

      if (xfade == null || durationMs < 80) {
        final concatResult = await _concatCopy(
          segmentPaths: [currentPath, segmentPaths[i]],
          outputPath: stepPath,
        );
        switch (concatResult) {
          case Failure(:final message, :final code):
            return Failure(message: message, code: code);
          case Success():
            currentDurationMs += incoming.visibleDurationMs;
            currentPath = stepPath;
        }
        continue;
      }

      final durationSec = durationMs / 1000.0;
      final offsetSec = (currentDurationMs / 1000.0) - durationSec;
      if (offsetSec <= 0) {
        final concatResult = await _concatCopy(
          segmentPaths: [currentPath, segmentPaths[i]],
          outputPath: stepPath,
        );
        switch (concatResult) {
          case Failure(:final message, :final code):
            return Failure(message: message, code: code);
          case Success():
            currentDurationMs += incoming.visibleDurationMs;
            currentPath = stepPath;
        }
        continue;
      }

      final filter = buildXfadeFilterComplex(
        xfadeName: xfade,
        durationSec: durationSec,
        offsetSec: offsetSec,
      );
      final prefixArgs = [
        '-y',
        '-i',
        _quote(currentPath),
        '-i',
        _quote(segmentPaths[i]),
        '-filter_complex',
        _quote(filter),
        '-map',
        '[v]',
        '-map',
        '[a]',
      ];
      final suffixArgs = [
        '-c:a',
        'aac',
        '-b:a',
        '128k',
        '-movflags',
        '+faststart',
        _quote(stepPath),
      ];

      switch (await _runVideoEncodeWithFallback(
        prefixArgs: prefixArgs,
        suffixArgs: suffixArgs,
        crf: 23,
        expectedDurationMs: math.max(
          1,
          currentDurationMs + incoming.visibleDurationMs - durationMs,
        ),
      )) {
        case Failure(:final message, :final code):
          return Failure(message: message, code: code);
        case Success():
          break;
      }
      if (!File(stepPath).existsSync()) {
        return const Failure(
          message: 'Could not apply clip transition.',
          code: 'XFADE_FAILED',
        );
      }
      currentDurationMs =
          currentDurationMs + incoming.visibleDurationMs - durationMs;
      currentPath = stepPath;
    }

    await File(currentPath).copy(outputPath);
    return const Success<void>(null);
  }

  Future<Result<void>> _concatCopy({
    required List<String> segmentPaths,
    required String outputPath,
  }) async {
    if (segmentPaths.length == 1) {
      await File(segmentPaths.first).copy(outputPath);
      return const Success<void>(null);
    }

    final listFile = File(p.join(p.dirname(outputPath), 'concat_list.txt'));
    final buffer = StringBuffer();
    for (final segment in segmentPaths) {
      buffer.writeln("file '${segment.replaceAll("'", "'\\''")}'");
    }
    await listFile.writeAsString(buffer.toString());

    final command = [
      '-y',
      '-f',
      'concat',
      '-safe',
      '0',
      '-i',
      _quote(listFile.path),
      '-c',
      'copy',
      _quote(outputPath),
    ].join(' ');

    return _runFfmpeg(command: command);
  }

  /// Mixes timeline audio onto [videoPath]. Returns [videoPath] when there is
  /// nothing to mix.
  Future<Result<String>> _mixTimelineAudio({
    required String videoPath,
    required String outputPath,
    required List<AudioTrack> tracks,
    double originalVolume = 1.0,
    bool originalDenoise = false,
    bool originalVoiceEnhance = false,
    double originalPitchSemitones = 0,
    String originalVoiceEffect = 'none',
    int videoEndMs = 0,
    bool autoDuck = true,
  }) async {
    final existing = tracks
        .where((t) => !t.muted && File(t.sourcePath).existsSync())
        .toList();
    final originalSilent = originalVolume <= 0.001;
    final hasVoiceFx = originalVoiceEffect != 'none' ||
        originalPitchSemitones.abs() > 0.05;
    final originalUntouched = !originalDenoise &&
        !originalVoiceEnhance &&
        !hasVoiceFx &&
        !originalSilent &&
        (originalVolume - 1.0).abs() < 0.001;
    if (existing.isEmpty && originalUntouched) {
      return Success(videoPath);
    }

    Future<Result<String>> run({required bool includeOriginalVideoAudio}) async {
      final mix = buildTimelineAudioMix(
        tracks: existing,
        includeOriginalVideoAudio: includeOriginalVideoAudio,
        originalVolume: originalVolume,
        originalDenoise: originalDenoise,
        originalVoiceEnhance: originalVoiceEnhance,
        originalPitchSemitones: originalPitchSemitones,
        originalVoiceEffect: originalVoiceEffect,
        videoEndMs: videoEndMs,
        autoDuck: autoDuck,
      );
      if (mix == null) {
        return Success(videoPath);
      }
      final command = <String>[
        '-y',
        '-i',
        _quote(videoPath),
        for (final path in mix.extraInputPaths) ...['-i', _quote(path)],
        '-filter_complex',
        _quote(mix.filterComplex),
        '-map',
        '0:v',
        '-map',
        '[aout]',
        '-c:v',
        'copy',
        '-c:a',
        'aac',
        '-b:a',
        '128k',
        '-shortest',
        '-movflags',
        '+faststart',
        _quote(outputPath),
      ].join(' ');

      switch (await _runFfmpeg(command: command)) {
        case Failure(:final message, :final code):
          return Failure(message: message, code: code);
        case Success():
          break;
      }
      if (!File(outputPath).existsSync()) {
        return const Failure(
          message: 'Could not mix timeline audio.',
          code: 'AUDIO_MIX_FAILED',
        );
      }
      return Success(outputPath);
    }

    final withVideo = await run(includeOriginalVideoAudio: true);
    if (withVideo is Success<String>) {
      return withVideo;
    }
    return run(includeOriginalVideoAudio: false);
  }

  /// Composites animated GIF / image stickers onto [videoPath].
  Future<Result<String>> _overlayMediaStickers({
    required String videoPath,
    required String outputPath,
    required List<StickerLayer> layers,
    required Directory workDir,
    required int outputWidth,
    required int outputHeight,
    required int fps,
  }) async {
    final resolved = <StickerOverlayInput>[];
    for (final layer in layers) {
      final path = layer.sourcePath;
      if (path == null || path.trim().isEmpty) continue;
      final local = await resolveStickerMediaPath(
        sourcePath: path,
        workDir: workDir,
      );
      if (local == null) {
        return Failure(
          message:
              'Could not load sticker media for export'
              '${layer.isGif ? ' (GIF)' : ''}.',
          code: 'STICKER_SOURCE_MISSING',
        );
      }
      resolved.add(StickerOverlayInput(layer: layer, localPath: local));
    }
    if (resolved.isEmpty) {
      await File(videoPath).copy(outputPath);
      return Success(outputPath);
    }

    final graph = buildStickerOverlayFilterComplex(
      inputs: resolved,
      outputWidth: outputWidth,
      outputHeight: outputHeight,
      fps: fps,
    );
    if (graph == null) {
      await File(videoPath).copy(outputPath);
      return Success(outputPath);
    }

    final parts = <String>['-y', '-i', _quote(videoPath)];
    for (final item in resolved) {
      if (item.layer.isGif) {
        parts.addAll([
          '-ignore_loop',
          '0',
          '-stream_loop',
          '-1',
          '-i',
          _quote(item.localPath),
        ]);
      } else {
        parts.addAll([
          '-loop',
          '1',
          '-i',
          _quote(item.localPath),
        ]);
      }
    }
    parts.addAll([
      '-filter_complex',
      '"${graph.filterComplex}"',
      '-map',
      '[${graph.outputLabel}]',
      '-map',
      '0:a?',
      '-r',
      '$fps',
    ]);
    final suffix = [
      '-c:a',
      'copy',
      '-shortest',
      '-movflags',
      '+faststart',
      _quote(outputPath),
    ];

    switch (await _runVideoEncodeWithFallback(
      prefixArgs: parts,
      suffixArgs: suffix,
      crf: 20,
    )) {
      case Failure(:final message, :final code):
        return Failure(message: message, code: code);
      case Success():
        break;
    }
    if (!File(outputPath).existsSync()) {
      return const Failure(
        message: 'Could not composite sticker overlays.',
        code: 'STICKER_OVERLAY_FAILED',
      );
    }
    return Success(outputPath);
  }

  /// Composites PIP videos/images onto [videoPath] using FFmpeg `overlay`.
  Future<Result<String>> _overlayPipLayers({
    required String videoPath,
    required String outputPath,
    required List<PipLayer> layers,
    required int outputWidth,
    required int outputHeight,
    required int fps,
  }) async {
    final usable = <PipLayer>[];
    for (final layer in layers) {
      if (layer.visibleDurationMs <= 0) continue;
      if (!File(layer.sourcePath).existsSync()) {
        return const Failure(
          message: 'A PIP source file is missing.',
          code: 'PIP_SOURCE_MISSING',
        );
      }
      usable.add(layer);
    }
    if (usable.isEmpty) return Success(videoPath);

    final parts = <String>['-y', '-i', _quote(videoPath)];
    for (final layer in usable) {
      if (layer.isImage) {
        parts.addAll([
          '-loop',
          '1',
          '-t',
          _seconds(layer.visibleDurationMs),
          '-i',
          _quote(layer.sourcePath),
        ]);
      } else {
        parts.addAll([
          '-ss',
          _seconds(layer.trimStartMs),
          '-t',
          _seconds(layer.visibleDurationMs),
          '-i',
          _quote(layer.sourcePath),
        ]);
      }
    }

    final filterParts = <String>[];
    var lastLabel = '0:v';
    for (var i = 0; i < usable.length; i++) {
      final layer = usable[i];
      final layout = pipExportLayout(
        layer: layer,
        outputWidth: outputWidth,
        outputHeight: outputHeight,
      );
      final w = layout.width.round().clamp(16, outputWidth);
      final h = layout.height.round().clamp(16, outputHeight);
      final x = layout.x.round();
      final y = layout.y.round();
      final startSec = layer.timelineStartMs / 1000.0;
      final endSec = layer.timelineEndMs / 1000.0;
      final pipLabel = 'pip$i';
      final shaped = 'pipshape$i';
      final outLabel = i == usable.length - 1 ? 'vout' : 'v$i';
      final inputIndex = i + 1;

      final cropInset = layer.cropInset.clamp(0.0, 0.4);
      final scaleFactor = 1.0 / (1.0 - 2 * cropInset).clamp(0.2, 1.0);
      final rotDeg = layer.rotation;
      final opacity = layer.opacity.clamp(0.0, 1.0);

      final chain = StringBuffer(
        '[$inputIndex:v]scale=${(w * scaleFactor).round()}:'
        '${(h * scaleFactor).round()}:force_original_aspect_ratio=increase,'
        'crop=$w:$h',
      );
      // Key the overlay right after crop, so the holes are already transparent
      // before rotate, opacity and the shape mask run on top of them.
      final keyFilter = buildChromaKeyAlphaFilter(layer.chromaKey);
      final keyed = keyFilter != null;
      if (keyed) {
        chain.write(',$keyFilter');
      }
      if (rotDeg != 0) {
        final rad = rotDeg * math.pi / 180;
        // A keyed overlay must not gain black corners from the rotation.
        chain.write(',rotate=$rad:ow=iw:oh=ih:c=${keyed ? 'none' : 'black'}');
      }
      if (opacity < 0.999) {
        chain.write(
          ',format=rgba,colorchannelmixer=aa=${opacity.toStringAsFixed(3)}',
        );
      } else if ((layer.mask == PipMask.circle ||
              layer.mask == PipMask.soft) &&
          !keyed) {
        chain.write(',format=rgba');
      }
      chain.write(',setsar=1[$pipLabel]');
      filterParts.add(chain.toString());

      var overlaySrc = pipLabel;
      if (layer.mask == PipMask.circle || layer.mask == PipMask.soft) {
        // Outside the circle is always cut; inside keeps whatever alpha the
        // chroma key left, so the two masks combine instead of fighting.
        final soft = layer.mask == PipMask.soft
            ? (layer.maskSoftness < 0.08 ? 0.45 : layer.maskSoftness)
            : layer.maskSoftness;
        final featherPx = (soft * 28).clamp(0.0, 36.0);
        final inside = keyed ? 'alpha(X,Y)' : '255';
        final alphaExpr = featherPx < 1
            ? "if(lte(hypot(X-W/2,Y-H/2),min(W,H)/2),$inside,0)"
            : "if(gt(hypot(X-W/2,Y-H/2),min(W,H)/2),0,"
                "if(lt(hypot(X-W/2,Y-H/2),min(W,H)/2-$featherPx),$inside,"
                "$inside*(1-(hypot(X-W/2,Y-H/2)-(min(W,H)/2-$featherPx))/$featherPx)))";
        filterParts.add(
          '[$pipLabel]geq='
          "lum='p(X,Y)':"
          "a='$alphaExpr'"
          '[$shaped]',
        );
        overlaySrc = shaped;
      }

      filterParts.add(
        '[$lastLabel][$overlaySrc]overlay=$x:$y:enable='
        "'between(t,$startSec,$endSec)'[$outLabel]",
      );
      lastLabel = outLabel;
    }

    parts.addAll([
      '-filter_complex',
      '"${filterParts.join(';')}"',
      '-map',
      '[vout]',
      '-map',
      '0:a?',
      '-r',
      '$fps',
    ]);
    final suffix = [
      '-c:a',
      'copy',
      '-movflags',
      '+faststart',
      '-shortest',
      _quote(outputPath),
    ];

    switch (await _runVideoEncodeWithFallback(
      prefixArgs: parts,
      suffixArgs: suffix,
      crf: 20,
    )) {
      case Failure(:final message, :final code):
        return Failure(message: message, code: code);
      case Success():
        break;
    }
    if (!File(outputPath).existsSync()) {
      return const Failure(
        message: 'Could not composite PIP layers.',
        code: 'PIP_OVERLAY_FAILED',
      );
    }
    return Success(outputPath);
  }

  Future<Result<void>> _runFfmpeg({
    required String command,
    int? expectedDurationMs,
    void Function(double localProgress)? onProgress,
  }) async {
    if (_cancelRequested) {
      return const Failure(message: 'Export cancelled.', code: 'CANCELLED');
    }

    final completer = Completer<Result<void>>();

    _activeSession = await FFmpegKit.executeAsync(
      command,
      (session) async {
        final returnCode = await session.getReturnCode();
        if (_cancelRequested) {
          if (!completer.isCompleted) {
            completer.complete(
              const Failure(message: 'Export cancelled.', code: 'CANCELLED'),
            );
          }
          return;
        }
        if (ReturnCode.isSuccess(returnCode)) {
          if (!completer.isCompleted) {
            completer.complete(const Success<void>(null));
          }
        } else if (!completer.isCompleted) {
          completer.complete(
            const Failure(
              message: 'Export failed. Please try again.',
              code: 'FFMPEG_FAILED',
            ),
          );
        }
      },
      null,
      expectedDurationMs == null
          ? null
          : (Statistics statistics) {
              final time = statistics.getTime();
              if (time <= 0) return;
              final ratio = (time / expectedDurationMs).clamp(0.0, 1.0);
              onProgress?.call(ratio);
            },
    );

    return completer.future;
  }

  /// Tries a platform hardware H.264 encoder when available and falls back
  /// seamlessly to `libx264 -preset veryfast` if hardware encoding fails.
  Future<Result<void>> _runVideoEncodeWithFallback({
    required List<String> prefixArgs,
    required List<String> suffixArgs,
    int crf = 20,
    int? expectedDurationMs,
    void Function(double ratio)? onProgress,
  }) async {
    final hwCodec = (Platform.isIOS || Platform.isMacOS)
        ? 'h264_videotoolbox'
        : Platform.isAndroid
            ? 'h264_mediacodec'
            : null;
    if (hwCodec != null) {
      final hwCmd = [
        ...prefixArgs,
        '-c:v',
        hwCodec,
        '-b:v',
        '8M',
        '-pix_fmt',
        'yuv420p',
        ...suffixArgs,
      ].join(' ');
      final hwRes = await _runFfmpeg(
        command: hwCmd,
        expectedDurationMs: expectedDurationMs,
        onProgress: onProgress,
      );
      if (hwRes is Success<void> || _cancelRequested) {
        return hwRes;
      }
    }

    final swCmd = [
      ...prefixArgs,
      '-c:v',
      'libx264',
      '-preset',
      'veryfast',
      '-crf',
      '$crf',
      '-pix_fmt',
      'yuv420p',
      ...suffixArgs,
    ].join(' ');
    return _runFfmpeg(
      command: swCmd,
      expectedDurationMs: expectedDurationMs,
      onProgress: onProgress,
    );
  }

  Future<Directory> _createWorkDir(String projectId) async {
    final exportsRoot = await editorExportsRootDirectory();
    final dir = Directory(
      p.join(
        exportsRoot.path,
        projectId,
        '${DateTime.now().millisecondsSinceEpoch}',
      ),
    );
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    unawaited(pruneOldExports(exportsRoot));
    return dir;
  }

  String _seconds(int ms) => (ms / 1000).toStringAsFixed(3);

  String _quote(String path) {
    if (Platform.isWindows) {
      return '"${path.replaceAll('"', r'\"')}"';
    }
    return "'${path.replaceAll("'", r"'\''")}'";
  }
}
