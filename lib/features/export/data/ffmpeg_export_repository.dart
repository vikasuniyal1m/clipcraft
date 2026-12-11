// FFmpeg export adapter — trim, scale, concat clips to MP4.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:ffmpeg_kit_flutter_new/statistics.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../../../core/api/api_result.dart';
import '../../projects/models/audio_track.dart';
import '../../projects/models/clip_transition.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/models/pip_layer.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../../projects/models/video_clip.dart';
import '../../editor/utils/reverse_clip_bake.dart';
import '../../editor/utils/speed_curve.dart';
import '../models/export_settings.dart';
import '../utils/audio_fx.dart';
import '../utils/chroma_key_export.dart';
import '../utils/clip_crop_export_mapper.dart';
import '../utils/clip_speed_export.dart';
import '../utils/curves_export.dart';
import '../utils/export_cleanup.dart';
import '../utils/ffmpeg_color_matrix_export.dart';
import '../utils/move_animation_export.dart';
import '../utils/pip_export_mapper.dart';
import '../utils/pve_color_filter_mapper.dart';
import '../utils/sticker_overlay_export.dart';
import '../utils/timeline_audio_mix.dart';
import '../utils/visual_effect_export_mapper.dart';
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

          if (project.pipLayers.isEmpty) {
            onProgress?.call(
              const ExportProgress(progress: 1, stage: 'Export complete'),
            );
            return Success(currentPath);
          }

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
              onProgress?.call(
                const ExportProgress(progress: 1, stage: 'Export complete'),
              );
              return Success(data);
          }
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
    required int outputWidth,
    required int outputHeight,
    required PreviewLook look,
    required int fps,
    required List<TextLayer> textLayers,
    required List<StickerLayer> stickerLayers,
    required List<String> overlayStack,
    void Function(double localProgress)? onProgress,
  }) async {
    // Privacy Blur bakes a blurred region into its own cached file ahead of
    // time (see VideoPrivacyBlurProcessor) rather than a live export-time
    // filter, so export just reads from that file instead of the original.
    final input = (clip.privacyBlur && clip.privacyBlurCachePath != null)
        ? clip.privacyBlurCachePath!
        : clip.sourcePath;
    if (!File(input).existsSync()) {
      return const Failure(
        message: 'A source video file is missing.',
        code: 'SOURCE_MISSING',
      );
    }

    final startSec = _seconds(clip.trimStartMs);
    final sourceDurationSec = _seconds(clip.trimmedSourceDurationMs);
    // Curves bake as constant average speed (FFmpeg setpts is not time-varying).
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
    // Reverse before speed so export matches InShot (reverse content, then rate).
    textFilter = appendVideoReverseFilter(
      textFilter,
      reversed: clip.reversed,
    );
    textFilter = appendVideoSpeedFilter(textFilter, speed);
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
    // Exact tone curve (preview only approximates this via the matrix above).
    final curveFx = ffmpegCurvesFilter(clip.filter.curvePoints);
    if (curveFx != null) {
      textFilter = '$textFilter,$curveFx';
    }

    final speedAf = buildClipSpeedAudioFilter(speed);
    final reverseAf = buildClipReverseAudioFilter(reversed: clip.reversed);
    final audioFilter = [
      ?reverseAf,
      ?speedAf,
    ].join(',');
    final audioFilterOrNull = audioFilter.isEmpty ? null : audioFilter;

    final commandParts = <String>[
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
      '-c:v',
      'libx264',
      '-preset',
      'medium',
      '-crf',
      '20',
      '-c:a',
      'aac',
      '-b:a',
      '192k',
      '-movflags',
      '+faststart',
      _quote(outputPath),
    ];
    final command = commandParts.join(' ');

    switch (await _runFfmpeg(
      command: command,
      expectedDurationMs: clip.visibleDurationMs,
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

  String? _buildTextFilter(TextLayer layer, VideoClip clip) {
    // Calculate if text layer is visible during this clip's timeline
    final clipTimelineStart = clip.timelineStartMs;
    final clipTimelineEnd = clip.timelineStartMs + clip.visibleDurationMs;
    final layerStart = layer.timelineStartMs + layer.trimStartMs;
    final layerEnd = layer.timelineStartMs + layer.effectiveTrimEndMs;
    
    // Check if text layer overlaps with this clip
    if (layerEnd < clipTimelineStart || layerStart > clipTimelineEnd) {
      return null;
    }
    
    // Calculate position (convert normalized -1 to 1 to percentage)
    final xPercent = (layer.x + 1) / 2 * 100;
    final yPercent = (layer.y + 1) / 2 * 100;

    // Build drawtext filter
    final fontColor = layer.color.replaceAll('#', '');
    final fontSize = layer.fontSize;
    final text = layer.text.replaceAll("'", "'\\''").replaceAll(":", "\\:");

    // Calculate enable expression for timing
    final startTime = (layerStart - clipTimelineStart) / 1000;
    final endTime = (layerEnd - clipTimelineStart) / 1000;
    final enable = "between(t,$startTime,$endTime)";

    // Slide/zoom/pop now animate for real (position + font size expressions,
    // evaluated per frame — same mechanism `enable` already relies on).
    // 'fade' stays a literal fade filter, applied below.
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
    final x = animatedPos.x;
    final y = animatedPos.y;
    final fontSizeExpr = animatedPos.fontSizeExpr;

    String animationFilter = '';
    if (layer.inAnimation == 'fade') {
      final inDurationSec = layer.inAnimationDurationMs / 1000;
      animationFilter += ',fade=t=in:st=$startTime:d=$inDurationSec:alpha=1';
    }
    if (layer.outAnimation == 'fade') {
      final outDurationSec = layer.outAnimationDurationMs / 1000;
      final outStartTime = endTime - outDurationSec;
      animationFilter += ',fade=t=out:st=$outStartTime:d=$outDurationSec:alpha=1';
    }

    // Basic font settings - using default fonts
    // Note: This is a simplified implementation. In production, implement proper font management.
    // Font path handling may need platform-specific adjustment.
    String fontPath;
    if (Platform.isWindows) {
      fontPath = 'C:/Windows/Fonts/arial.ttf';
    } else if (Platform.isLinux) {
      fontPath = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';
    } else {
      fontPath = '/System/Library/Fonts/Helvetica.ttc';
    }
    
    // Apply opacity if needed
    String alphaFilter = '';
    if (layer.opacity < 1.0) {
      final alpha = (layer.opacity * 255).round();
      alphaFilter = ":alpha=$alpha";
    }
    
    final fontSizeParam = fontSizeExpr ?? '$fontSize';
    return "drawtext=text='$text':fontfile='$fontPath':fontsize=$fontSizeParam:fontcolor=$fontColor:x=$x:y=$y:enable='$enable'$alphaFilter$animationFilter";
  }

  String? _buildStickerFilter(StickerLayer layer, VideoClip clip) {
    // GIF / image stickers are composited in [_overlayMediaStickers].
    if (!layer.isEmoji) return null;
    final clipTimelineStart = clip.timelineStartMs;
    final clipTimelineEnd = clip.timelineStartMs + clip.visibleDurationMs;
    final layerStart = layer.timelineStartMs;
    final layerEnd = layer.timelineStartMs + layer.visibleDurationMs;
    if (layerEnd < clipTimelineStart || layerStart > clipTimelineEnd) {
      return null;
    }
    final xPercent = (layer.x + 1) / 2 * 100;
    final yPercent = (layer.y + 1) / 2 * 100;
    final startTime = (layerStart - clipTimelineStart) / 1000;
    final endTime = (layerEnd - clipTimelineStart) / 1000;
    final enable = "between(t,$startTime,$endTime)";

    String fontPath;
    if (Platform.isWindows) {
      fontPath = 'C:/Windows/Fonts/seguiemj.ttf';
    } else if (Platform.isLinux) {
      fontPath = '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf';
    } else {
      fontPath = '/System/Library/Fonts/Apple Color Emoji.ttc';
    }
    String alphaFilter = '';
    if (layer.opacity < 1.0) {
      final alpha = (layer.opacity * 255).round();
      alphaFilter = ":alpha=$alpha";
    }
    final glyph = (layer.glyph == null || layer.glyph!.isEmpty)
        ? '*'
        : layer.glyph!.replaceAll("'", "'\\''").replaceAll(':', '\\:');
    final fontSize = (48 * layer.scale).round().clamp(16, 200);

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
    final fontSizeParam = animatedPos.fontSizeExpr ?? '$fontSize';
    return "drawtext=text='$glyph':fontfile='$fontPath':fontsize=$fontSizeParam:fontcolor=FFFFFF:x=${animatedPos.x}:y=${animatedPos.y}:enable='$enable'$alphaFilter";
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
      final command = [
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
        '-c:v',
        'libx264',
        '-preset',
        'veryfast',
        '-crf',
        '23',
        '-c:a',
        'aac',
        '-b:a',
        '128k',
        '-movflags',
        '+faststart',
        _quote(stepPath),
      ].join(' ');

      switch (await _runFfmpeg(
        command: command,
        expectedDurationMs:
            currentDurationMs + incoming.visibleDurationMs - durationMs,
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
    int videoEndMs = 0,
    bool autoDuck = true,
  }) async {
    final existing = tracks
        .where((t) => !t.muted && File(t.sourcePath).existsSync())
        .toList();
    final originalSilent = originalVolume <= 0.001;
    final originalUntouched = !originalDenoise &&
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
      '-c:v',
      'libx264',
      '-preset',
      'medium',
      '-crf',
      '20',
      '-c:a',
      'copy',
      '-shortest',
      '-movflags',
      '+faststart',
      _quote(outputPath),
    ]);

    switch (await _runFfmpeg(command: parts.join(' '))) {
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
      } else if (layer.mask == PipMask.circle && !keyed) {
        chain.write(',format=rgba');
      }
      chain.write(',setsar=1[$pipLabel]');
      filterParts.add(chain.toString());

      var overlaySrc = pipLabel;
      if (layer.mask == PipMask.circle) {
        // Outside the circle is always cut; inside keeps whatever alpha the
        // chroma key left, so the two masks combine instead of fighting.
        final inside = keyed ? 'alpha(X,Y)' : '255';
        filterParts.add(
          '[$pipLabel]geq='
          "lum='p(X,Y)':"
          "a='if(lte(hypot(X-W/2,Y-H/2),min(W,H)/2),$inside,0)'"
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
      '-c:v',
      'libx264',
      '-preset',
      'medium',
      '-crf',
      '20',
      '-c:a',
      'copy',
      '-r',
      '$fps',
      '-movflags',
      '+faststart',
      '-shortest',
      _quote(outputPath),
    ]);

    switch (await _runFfmpeg(command: parts.join(' '))) {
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

  Future<Directory> _createWorkDir(String projectId) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(
      p.join(
        docs.path,
        'editor_exports',
        projectId,
        '${DateTime.now().millisecondsSinceEpoch}',
      ),
    );
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    unawaited(pruneOldExports(Directory(p.join(docs.path, 'editor_exports'))));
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
