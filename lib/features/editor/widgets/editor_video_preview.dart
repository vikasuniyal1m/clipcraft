// Video preview pane — plays the selected timeline clip within trim bounds.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../../projects/models/editor_project.dart';
import '../../projects/models/video_clip.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../providers/editor_playback_provider.dart';
import '../providers/editor_provider.dart';
import '../utils/timeline_layout.dart';
import 'editor_crop_panel.dart';

/// Plays [clip] inside the project canvas (controls live in [EditorPlaybackBar]).
class EditorVideoPreview extends ConsumerStatefulWidget {
  /// Creates a preview for [clip] on [project] canvas.
  const EditorVideoPreview({
    super.key,
    required this.project,
    required this.clip,
    this.cropOverride,
    this.ignoreClipCrop = false,
  });

  /// Parent project (canvas aspect ratio).
  final EditorProject project;

  /// Clip to preview.
  final VideoClip clip;

  /// Live crop draft while the Crop tool is open.
  final CropDraft? cropOverride;

  /// When true (Canvas tool), skip clip crop so only canvas scale/pan applies.
  final bool ignoreClipCrop;

  @override
  ConsumerState<EditorVideoPreview> createState() =>
      _EditorVideoPreviewState();
}

class _EditorVideoPreviewState extends ConsumerState<EditorVideoPreview> {
  VideoPlayerController? _controller;
  Object? _initError;
  int _trimStartMs = 0;
  int _trimEndMs = 0;

  @override
  void initState() {
    super.initState();
    _initController(widget.clip, _effectiveTrim(widget.clip));
  }

  @override
  void didUpdateWidget(covariant EditorVideoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    final trim = _effectiveTrim(widget.clip);
    if (oldWidget.clip.id != widget.clip.id ||
        oldWidget.clip.sourcePath != widget.clip.sourcePath) {
      _initController(widget.clip, trim);
      return;
    }
    if (_trimStartMs != trim.startMs || _trimEndMs != trim.endMs) {
      _applyTrimBounds(trim);
    }
  }

  ({int startMs, int endMs}) _effectiveTrim(VideoClip clip) {
    final preview = ref.read(trimPreviewProvider(clip.id));
    if (preview != null) {
      return clampTrimRange(
        clip: clip,
        startMs: preview.startMs,
        endMs: preview.endMs,
      );
    }
    return (
      startMs: clip.trimStartMs,
      endMs: clip.effectiveTrimEndMs,
    );
  }

  Future<void> _initController(
    VideoClip clip,
    ({int startMs, int endMs}) trim,
  ) async {
    final old = _controller;
    if (old != null) {
      ref.read(editorPlaybackProvider.notifier).unbind(old);
      await old.dispose();
    }
    _controller = null;
    _initError = null;

    final file = File(clip.sourcePath);
    if (!file.existsSync()) {
      setState(() => _initError = 'Video file is missing.');
      return;
    }

    final controller = VideoPlayerController.file(
      file,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    setState(() => _controller = controller);

    try {
      await controller.initialize();
      await controller.setLooping(false);
      await controller.setVolume(0);
      await controller.seekTo(Duration(milliseconds: trim.startMs));
      await controller.play();
      await controller.pause();
      controller.addListener(_onPlaybackTick);
      _trimStartMs = trim.startMs;
      _trimEndMs = trim.endMs;
      if (!mounted) return;
      final muted = ref.read(clipMutedProvider(widget.project.id));
      if (!ref.read(editorPlaybackProvider).isScrubbing) {
        await controller.setVolume(muted ? 0 : 1);
      }
      await ref.read(editorPlaybackProvider.notifier).bind(
            controller: controller,
            trimStartMs: trim.startMs,
            trimEndMs: trim.endMs,
          );
      if (!mounted) return;
      setState(() {});
    } catch (error) {
      await controller.dispose();
      if (mounted) {
        setState(() {
          _controller = null;
          _initError = error;
        });
      }
    }
  }

  void _applyTrimBounds(({int startMs, int endMs}) trim) {
    _trimStartMs = trim.startMs;
    _trimEndMs = trim.endMs;
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final pos = controller.value.position.inMilliseconds;
    if (pos < _trimStartMs || pos >= _trimEndMs) {
      controller.seekTo(Duration(milliseconds: _trimStartMs));
    }
    ref.read(editorPlaybackProvider.notifier).updateTrim(
          trimStartMs: _trimStartMs,
          trimEndMs: _trimEndMs,
        );
  }

  void _onPlaybackTick() {
    if (ref.read(editorPlaybackProvider).isScrubbing) return;
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final positionMs = controller.value.position.inMilliseconds;
    final playing = controller.value.isPlaying;
    if (playing && positionMs >= _trimEndMs) {
      controller.pause();
      controller.seekTo(Duration(milliseconds: _trimStartMs));
    } else if (playing && positionMs < _trimStartMs) {
      controller.seekTo(Duration(milliseconds: _trimStartMs));
    }
  }

  @override
  void dispose() {
    final c = _controller;
    _controller?.removeListener(_onPlaybackTick);
    if (c != null) {
      // Provider may already be disposed with the route.
      try {
        ref.read(editorPlaybackProvider.notifier).unbind(c);
      } catch (_) {}
    }
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(trimPreviewProvider(widget.clip.id));
    final muted = ref.watch(clipMutedProvider(widget.project.id));
    final scrubbing = ref.watch(
      editorPlaybackProvider.select((s) => s.isScrubbing),
    );
    final trim = _effectiveTrim(widget.clip);
    if (_trimStartMs != trim.startMs || _trimEndMs != trim.endMs) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _applyTrimBounds(trim);
      });
    }

    final controller = _controller;
    if (!scrubbing &&
        controller != null &&
        controller.value.isInitialized) {
      final vol = muted ? 0.0 : 1.0;
      if (controller.value.volume != vol) {
        controller.setVolume(vol);
      }
    }

    return Stack(
      alignment: Alignment.center,
      fit: StackFit.expand,
      children: [
        if (_initError != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _initError.toString(),
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          )
        else if (controller == null || !controller.value.isInitialized)
          Center(
            child: CircularProgressIndicator(
              color: context.editorHomeTheme.linkTextColor,
            ),
          )
        else
          _CroppedPlayer(
            controller: controller,
            clip: widget.clip,
            cropOverride: widget.cropOverride,
            ignoreClipCrop: widget.ignoreClipCrop,
          ),
      ],
    );
  }
}

class _CroppedPlayer extends StatelessWidget {
  const _CroppedPlayer({
    required this.controller,
    required this.clip,
    this.cropOverride,
    this.ignoreClipCrop = false,
  });

  final VideoPlayerController controller;
  final VideoClip clip;
  final CropDraft? cropOverride;
  final bool ignoreClipCrop;

  @override
  Widget build(BuildContext context) {
    final size = controller.value.size;
    final video = SizedBox(
      width: size.width,
      height: size.height,
      child: RepaintBoundary(child: VideoPlayer(controller)),
    );

    // Canvas mode: sharp contain only — frame handles scale/pan.
    if (ignoreClipCrop && cropOverride == null) {
      return FittedBox(
        fit: BoxFit.contain,
        clipBehavior: Clip.hardEdge,
        child: video,
      );
    }

    final zoom = cropOverride?.previewZoom ?? clip.cropPreviewZoom;
    final ox = cropOverride?.offsetX ?? clip.cropOffsetX;
    final oy = cropOverride?.offsetY ?? clip.cropOffsetY;
    final aspect = cropOverride?.aspect.aspectRatio;

    // Contain keeps native pixels sharp; high filterQuality for zoom/pan.
    Widget framed = FittedBox(
      fit: aspect == null ? BoxFit.contain : BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: Transform.translate(
        offset: Offset(ox * 40, oy * 40),
        filterQuality: FilterQuality.high,
        child: Transform.scale(
          scale: zoom,
          filterQuality: FilterQuality.high,
          child: video,
        ),
      ),
    );

    if (aspect != null) {
      framed = Center(
        child: AspectRatio(aspectRatio: aspect, child: framed),
      );
    }

    return ClipRect(child: framed);
  }
}
