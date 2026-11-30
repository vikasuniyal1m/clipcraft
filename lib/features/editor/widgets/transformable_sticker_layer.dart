// Shared sticker-layer canvas widget — same transform/animation/gesture
// behaviour as the video editor, reused as-is by the photo editor so both
// editors' stickers (emoji, static image, GIF, blend modes, in/out/loop
// animations) look and move identically. Originally lived as a private
// class inside editor_video_preview.dart; extracted here, unchanged, so it
// can be shared instead of re-implemented per editor.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lottie/lottie.dart';

import '../../../core/api/api_result.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/sticker.dart' as sticker_model;
import '../../projects/models/sticker_layer.dart';
import '../../projects/providers/projects_provider.dart';
import '../providers/editor_provider.dart';
import 'playhead_synced_gif.dart';
import 'sticker_blend_layer.dart';

/// A draggable/pinchable sticker overlay positioned via normalized -1..1
/// [StickerLayer.x]/[StickerLayer.y], with full in/out/loop animation
/// support and emoji/image/GIF rendering — the same widget the video
/// editor's canvas uses for its sticker layers.
class TransformableStickerLayer extends ConsumerStatefulWidget {
  const TransformableStickerLayer({
    super.key,
    required this.layer,
    required this.canvasSize,
    required this.isSelected,
    required this.onTap,
    required this.onUpdateLayer,
    required this.playbackPositionMs,
    this.canvasKey,
  });

  final StickerLayer layer;
  final Size canvasSize;
  final bool isSelected;
  final VoidCallback onTap;
  final ValueChanged<StickerLayer> onUpdateLayer;
  final int playbackPositionMs;

  /// Key on the ancestor Stack that [canvasSize] was measured from. When
  /// given, drag deltas are computed by converting the finger's GLOBAL
  /// focal point into that Stack's own local coordinate space via its
  /// RenderBox, instead of assuming the global pixel delta already lines
  /// up 1:1 with [canvasSize]'s units — a safe default for the video
  /// editor's canvas (no ancestor transform sits between it and the
  /// screen), but not guaranteed for every host (e.g. one that scales its
  /// preview to fit), where skipping this caused drags to fall short of
  /// the real edges.
  final GlobalKey? canvasKey;

  @override
  ConsumerState<TransformableStickerLayer> createState() =>
      _TransformableStickerLayerState();
}

class _TransformableStickerLayerState
    extends ConsumerState<TransformableStickerLayer>
    with TickerProviderStateMixin {
  double _initialScale = 1.0;
  double _initialRotation = 0.0;
  Offset _initialPosition = Offset.zero;
  Offset _startDragPosition = Offset.zero;
  sticker_model.Sticker? _sticker;
  StickerLayer? _dragLayer;
  late AnimationController _loopAnimationController;
  late Animation<double> _loopAnimation;
  late AnimationController _demoController;
  String? _demoKey;

  @override
  void initState() {
    super.initState();
    _loopAnimationController = AnimationController(
      duration: Duration(milliseconds: widget.layer.loopAnimationDurationMs),
      vsync: this,
    );
    _loopAnimation = CurvedAnimation(
      parent: _loopAnimationController,
      curve: Curves.easeInOut,
    );
    _demoController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _syncLoopController(forceRestart: true);
    _loadSticker();
  }

  Future<void> _loadSticker() async {
    final result = await ref
        .read(stickerRepositoryProvider)
        .getStickerById(widget.layer.stickerId);
    if (!mounted) return;
    setState(() {
      switch (result) {
        case Success(data: final sticker):
          _sticker = sticker;
        case Failure():
          _sticker = null;
      }
    });
  }

  void _syncLoopController({bool forceRestart = false}) {
    final duration = Duration(
      milliseconds: widget.layer.loopAnimationDurationMs.clamp(100, 5000),
    );
    if (_loopAnimationController.duration != duration) {
      _loopAnimationController.duration = duration;
    }
    if (widget.layer.loopAnimation != 'none') {
      final reverse =
          widget.layer.loopAnimation == 'pulse' ||
          widget.layer.loopAnimation == 'bounce';
      if (!_loopAnimationController.isAnimating) {
        _loopAnimationController.repeat(reverse: reverse);
      } else if (forceRestart) {
        _loopAnimationController
          ..stop()
          ..reset()
          ..repeat(reverse: reverse);
      }
    } else {
      _loopAnimationController.stop();
      _loopAnimationController.reset();
    }
  }

  void _syncDemoController(LayerAnimationDemo? demo) {
    if (demo == null || demo.layerId != widget.layer.id) {
      if (_demoKey != null) {
        _demoKey = null;
        _demoController.stop();
        _demoController.reset();
      }
      return;
    }
    final key =
        '${demo.layerId}|${demo.phase}|${demo.startedAtMs}|${demo.durationMs}';
    if (key == _demoKey) return;
    _demoKey = key;
    _demoController.duration = Duration(
      milliseconds: demo.durationMs.clamp(120, 5000),
    );
    _demoController
      ..stop()
      ..reset();
    if (demo.phase == 'loop') {
      final reverse =
          widget.layer.loopAnimation == 'pulse' ||
          widget.layer.loopAnimation == 'bounce';
      _demoController.repeat(reverse: reverse);
    } else {
      unawaited(_demoController.forward());
    }
  }

  double _getInAnimationProgress(LayerAnimationDemo? demo) {
    if (demo != null) {
      if (demo.phase == 'in') return _demoController.value.clamp(0.0, 1.0);
      if (demo.phase == 'out' || demo.phase == 'loop') return 1.0;
    }
    if (widget.layer.inAnimation == 'none') return 1.0;
    final layerStart = widget.layer.timelineStartMs;
    final progress =
        (widget.playbackPositionMs - layerStart) /
        widget.layer.inAnimationDurationMs;
    if (progress < 0) return 0.0;
    if (progress > 1) return 1.0;
    return progress.clamp(0.0, 1.0);
  }

  double _getOutAnimationProgress(LayerAnimationDemo? demo) {
    if (demo != null) {
      if (demo.phase == 'out') return _demoController.value.clamp(0.0, 1.0);
      return 0.0;
    }
    if (widget.layer.outAnimation == 'none') return 0.0;
    final layerEnd = widget.layer.timelineEndMs;
    final animationStart = layerEnd - widget.layer.outAnimationDurationMs;
    final progress =
        (widget.playbackPositionMs - animationStart) /
        widget.layer.outAnimationDurationMs;
    if (progress < 0) return 0.0;
    if (progress > 1) return 1.0;
    return progress.clamp(0.0, 1.0);
  }

  double _getLoopAnimationValue(LayerAnimationDemo? demo) {
    if (demo != null) {
      if (demo.phase == 'loop') return _demoController.value;
      return 0.0;
    }
    if (widget.layer.loopAnimation == 'none') return 0.0;
    return _loopAnimation.value;
  }

  /// Converts a GLOBAL point into [widget.canvasKey]'s own local
  /// coordinate space, so the drag delta lines up with [widget.canvasSize]
  /// even if something between that Stack and the screen scales/offsets
  /// it. Returns null (falls back to the raw global point) when no key is
  /// given or it hasn't been laid out yet.
  Offset? _resolveLocalPoint(Offset global) {
    final renderObject = widget.canvasKey?.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    return renderObject.globalToLocal(global);
  }

  double _easeOutCubic(double t) => 1 - (1 - t) * (1 - t) * (1 - t);

  double _easeInCubic(double t) => t * t * t;

  double _easeInOutCubic(double t) =>
      t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;

  @override
  void didUpdateWidget(covariant TransformableStickerLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragLayer != null &&
        (widget.layer.x != oldWidget.layer.x ||
            widget.layer.y != oldWidget.layer.y ||
            widget.layer.scale != oldWidget.layer.scale ||
            widget.layer.rotation != oldWidget.layer.rotation)) {
      _dragLayer = null;
    }
    if (oldWidget.layer.stickerId != widget.layer.stickerId) {
      _loadSticker();
    }
    if (oldWidget.layer.loopAnimation != widget.layer.loopAnimation ||
        oldWidget.layer.loopAnimationDurationMs !=
            widget.layer.loopAnimationDurationMs) {
      _syncLoopController(forceRestart: true);
    }
  }

  @override
  void dispose() {
    _loopAnimationController.dispose();
    _demoController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final demo = ref.read(stickerAnimationDemoProvider);
    _syncDemoController(
      (demo != null && demo.layerId == widget.layer.id) ? demo : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final layer = _dragLayer ?? widget.layer;
    final halfW = widget.canvasSize.width / 2;
    final halfH = widget.canvasSize.height / 2;
    final demo = ref.watch(stickerAnimationDemoProvider);
    final activeDemo = (demo != null && demo.layerId == widget.layer.id)
        ? demo
        : null;

    ref.listen<LayerAnimationDemo?>(stickerAnimationDemoProvider, (prev, next) {
      _syncDemoController(
        (next != null && next.layerId == widget.layer.id) ? next : null,
      );
    });

    return AnimatedBuilder(
      animation: Listenable.merge([_loopAnimationController, _demoController]),
      // Sticker artwork is static per State build; don't re-resolve it (and
      // hit the disk for existsSync) on every loop-animation tick.
      child: Center(child: _buildStickerContent(home, layer)),
      builder: (context, content) {
        final inProgress = _easeOutCubic(_getInAnimationProgress(activeDemo));
        final outProgress = _easeInCubic(_getOutAnimationProgress(activeDemo));
        final loopValue = _getLoopAnimationValue(activeDemo);

        var animatedOpacity = layer.opacity;
        var animatedScale = layer.scale;
        var animatedOffset = Offset.zero;

        switch (layer.inAnimation) {
          case 'fade':
            animatedOpacity = layer.opacity * inProgress;
          case 'slideUp':
            animatedOffset = Offset(0, (1 - inProgress) * 100);
            animatedOpacity = layer.opacity * inProgress;
          case 'slideDown':
            animatedOffset = Offset(0, (1 - inProgress) * -100);
            animatedOpacity = layer.opacity * inProgress;
          case 'slideLeft':
            animatedOffset = Offset((1 - inProgress) * 100, 0);
            animatedOpacity = layer.opacity * inProgress;
          case 'slideRight':
            animatedOffset = Offset((1 - inProgress) * -100, 0);
            animatedOpacity = layer.opacity * inProgress;
          case 'zoom':
            animatedScale = layer.scale * (0.15 + 0.85 * inProgress);
            animatedOpacity = layer.opacity * inProgress;
          case 'pop':
            final popProgress = _easeOutCubic(inProgress);
            animatedScale = layer.scale * (0.5 + 0.5 * popProgress);
            animatedOpacity = layer.opacity * popProgress;
          case 'none':
          default:
            break;
        }

        switch (layer.outAnimation) {
          case 'fade':
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'slideUp':
            animatedOffset = animatedOffset + Offset(0, outProgress * -100);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'slideDown':
            animatedOffset = animatedOffset + Offset(0, outProgress * 100);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'slideLeft':
            animatedOffset = animatedOffset + Offset(outProgress * -100, 0);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'slideRight':
            animatedOffset = animatedOffset + Offset(outProgress * 100, 0);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'zoom':
            animatedScale = animatedScale * (1 - outProgress * 0.85);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'none':
          default:
            break;
        }

        switch (layer.loopAnimation) {
          case 'pulse':
            final pulseValue = 0.88 + 0.12 * _easeInOutCubic(loopValue);
            animatedScale = animatedScale * pulseValue;
          case 'bounce':
            final bounceValue = (1 - _easeInOutCubic(loopValue)) * -12;
            animatedOffset = animatedOffset + Offset(0, bounceValue);
          case 'shake':
            final shakeValue = math.sin(loopValue * math.pi * 2) * 8;
            animatedOffset = animatedOffset + Offset(shakeValue, 0);
          case 'none':
          default:
            break;
        }

        return Align(
          // No ±1 clamp — see the matching comment in
          // transformable_text_layer.dart; clamping here (and in the drag
          // handler below) was what made dragging stop dead at the canvas
          // edge.
          alignment: Alignment(layer.x, layer.y),
          child: Transform.translate(
            offset: animatedOffset,
            child: Transform.rotate(
              angle: layer.rotation * math.pi / 180,
              child: Transform.scale(
                scale: animatedScale,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onTap,
                  onScaleStart: (details) {
                    widget.onTap();
                    setState(() {
                      _dragLayer = layer;
                      _initialPosition = Offset(layer.x, layer.y);
                      _startDragPosition =
                          _resolveLocalPoint(details.focalPoint) ??
                          details.focalPoint;
                      _initialScale = layer.scale;
                      _initialRotation = layer.rotation.toDouble();
                    });
                  },
                  onScaleUpdate: (details) {
                    if (_dragLayer == null) return;
                    final current =
                        _resolveLocalPoint(details.focalPoint) ??
                        details.focalPoint;
                    final delta = current - _startDragPosition;
                    final next = widget.layer.copyWith(
                      // Unbounded — see the comment on Align above.
                      x: _initialPosition.dx + delta.dx / halfW,
                      y: _initialPosition.dy + delta.dy / halfH,
                      scale: (_initialScale * details.scale).clamp(0.1, 5.0),
                      rotation:
                          (_initialRotation +
                                  details.rotation * (180 / math.pi))
                              .round(),
                    );
                    setState(() => _dragLayer = next);
                  },
                  onScaleEnd: (_) {
                    final live = _dragLayer;
                    setState(() {
                      _dragLayer = null;
                      _initialPosition = Offset.zero;
                      _startDragPosition = Offset.zero;
                      _initialScale = 1.0;
                      _initialRotation = 0.0;
                    });
                    if (live != null) {
                      // Clamp only the position we COMMIT, not the live
                      // drag feedback above (which stays unbounded so the
                      // drag never feels like it stops dead at the edge).
                      // Without this, releasing a sticker past the canvas
                      // edge left its Align box entirely outside the
                      // ancestor Stack's hit-testable area — since Flutter
                      // only hit-tests within a RenderBox's own laid-out
                      // size, the sticker became permanently untouchable
                      // (no tap/drag could ever reach it again).
                      widget.onUpdateLayer(
                        live.copyWith(
                          x: live.x.clamp(-1.0, 1.0),
                          y: live.y.clamp(-1.0, 1.0),
                        ),
                      );
                    }
                  },
                  child: SizedBox(
                    width: 88,
                    height: 88,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        StickerBlendLayer(
                          blendMode: layer.blendMode,
                          child: Opacity(
                            opacity: animatedOpacity.clamp(0.0, 1.0),
                            child: content,
                          ),
                        ),
                        if (widget.isSelected)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: Container(
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: home.linkTextColor,
                                    width: 2,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildStickerContent(EditorHomeTheme home, StickerLayer layer) {
    if (layer.isEmoji) {
      return Text(layer.glyph!, style: const TextStyle(fontSize: 48));
    }

    if (layer.isLottie) {
      return Lottie.asset(
        layer.lottieAssetPath!,
        width: 72,
        height: 72,
        fit: BoxFit.contain,
        repeat: true,
        errorBuilder: (_, _, _) => Icon(
          Icons.auto_awesome,
          color: home.linkTextColor,
          size: 40,
        ),
      );
    }

    if (layer.isGif) {
      final localMs = (widget.playbackPositionMs - layer.timelineStartMs).clamp(
        0,
        1 << 30,
      );
      return PlayheadSyncedGif(
        source: layer.sourcePath!,
        localTimelineMs: localMs,
        size: 72,
      );
    }

    final imagePath =
        layer.sourcePath ?? _sticker?.source;
    if (imagePath?.isNotEmpty ?? false) {
      final path = imagePath!.trim();
      if (path.startsWith('http://') || path.startsWith('https://')) {
        return Image.network(
          path,
          width: 72,
          height: 72,
          cacheWidth: 216,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => Icon(
            Icons.broken_image_rounded,
            color: home.linkTextColor,
            size: 40,
          ),
        );
      }
      if (path.startsWith('assets/')) {
        return Image.asset(
          path,
          width: 72,
          height: 72,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => Icon(
            Icons.broken_image_rounded,
            color: home.linkTextColor,
            size: 40,
          ),
        );
      }
      final file = File(path);
      if (file.existsSync()) {
        return Image.file(
          file,
          width: 72,
          height: 72,
          fit: BoxFit.contain,
          cacheWidth: 216,
          gaplessPlayback: true,
          filterQuality: FilterQuality.low,
          errorBuilder: (_, _, _) => Icon(
            Icons.broken_image_rounded,
            color: home.linkTextColor,
            size: 40,
          ),
        );
      }
    }

    return Icon(
      Icons.sticky_note_2_rounded,
      color: home.linkTextColor,
      size: 40,
    );
  }
}
