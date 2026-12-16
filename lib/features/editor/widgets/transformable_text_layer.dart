// Shared text-layer canvas widget — same transform/animation/gesture
// behaviour as the video editor, reused as-is by the photo editor so text
// drags/pinches/rotates identically in both. Originally lived as a private
// class inside editor_video_preview.dart; extracted here, unchanged, so it
// can be shared instead of re-implemented per editor.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/text_layer.dart';
import '../models/caption_word.dart';
import '../providers/editor_provider.dart';
import '../utils/text_fonts.dart';

/// A draggable/pinchable text overlay positioned via normalized -1..1
/// [TextLayer.x]/[TextLayer.y], with full in/out/loop animation support and
/// styled text rendering (fill/stroke/shadow/background) — the same widget
/// the video editor's canvas uses for its text layers.
class TransformableTextLayer extends ConsumerStatefulWidget {
  const TransformableTextLayer({
    super.key,
    required this.layer,
    required this.canvasSize,
    required this.isSelected,
    required this.onTap,
    required this.onUpdateLayer,
    required this.playbackPositionMs,
    this.canvasKey,
    this.onDelete,
  });

  final TextLayer layer;
  final Size canvasSize;
  final bool isSelected;
  final VoidCallback onTap;
  final ValueChanged<TextLayer> onUpdateLayer;
  final int playbackPositionMs;

  /// Optional quick-delete callback shown as a top-right `×` badge while
  /// [isSelected] is true (gives immediate 1-tap removal for captions/text).
  final VoidCallback? onDelete;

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
  ConsumerState<TransformableTextLayer> createState() =>
      _TransformableTextLayerState();
}

class _TransformableTextLayerState extends ConsumerState<TransformableTextLayer>
    with TickerProviderStateMixin {
  double _initialScale = 1.0;
  double _initialRotation = 0.0;
  Offset _initialPosition = Offset.zero;
  Offset _startDragPosition = Offset.zero;
  double _dragTravelX = 1.0;
  double _dragTravelY = 1.0;
  TextLayer? _dragLayer;
  final GlobalKey _contentKey = GlobalKey();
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

  @override
  void didUpdateWidget(covariant TransformableTextLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragLayer != null &&
        (widget.layer.x != oldWidget.layer.x ||
            widget.layer.y != oldWidget.layer.y ||
            widget.layer.scale != oldWidget.layer.scale ||
            widget.layer.rotation != oldWidget.layer.rotation)) {
      _dragLayer = null;
    }
    if (oldWidget.layer.loopAnimation != widget.layer.loopAnimation) {
      _syncLoopController(forceRestart: true);
    } else if (oldWidget.layer.loopAnimationDurationMs !=
        widget.layer.loopAnimationDurationMs) {
      _syncLoopController();
    }
  }

  @override
  void dispose() {
    _loopAnimationController.dispose();
    _demoController.dispose();
    super.dispose();
  }

  /// Calculate in animation progress (0 to 1) based on timeline position
  double _getInAnimationProgress(LayerAnimationDemo? demo) {
    if (demo != null) {
      if (demo.phase == 'in') return _demoController.value.clamp(0.0, 1.0);
      if (demo.phase == 'out' || demo.phase == 'loop') return 1.0;
    }
    if (widget.layer.inAnimation == 'none') return 1.0;

    final layerStart = widget.layer.timelineStartMs + widget.layer.trimStartMs;
    final progress =
        (widget.playbackPositionMs - layerStart) /
        widget.layer.inAnimationDurationMs;

    if (progress < 0) return 0.0;
    if (progress > 1) return 1.0;
    return progress.clamp(0.0, 1.0);
  }

  /// Calculate out animation progress (0 to 1) based on timeline position
  double _getOutAnimationProgress(LayerAnimationDemo? demo) {
    if (demo != null) {
      if (demo.phase == 'out') return _demoController.value.clamp(0.0, 1.0);
      return 0.0;
    }
    if (widget.layer.outAnimation == 'none') return 0.0;

    final layerEnd =
        widget.layer.timelineStartMs + widget.layer.effectiveTrimEndMs;
    final animationStart = layerEnd - widget.layer.outAnimationDurationMs;
    final progress =
        (widget.playbackPositionMs - animationStart) /
        widget.layer.outAnimationDurationMs;

    if (progress < 0) return 0.0;
    if (progress > 1) return 1.0;
    return progress.clamp(0.0, 1.0);
  }

  /// Get loop animation value (0 to 1, repeated)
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

  /// Apply easing curve to animation progress
  double _easeOutCubic(double t) {
    return 1 - (1 - t) * (1 - t) * (1 - t);
  }

  double _easeInCubic(double t) {
    return t * t * t;
  }

  double _easeInOutCubic(double t) {
    return t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
  }

  Color _parseColor(String hexColor) {
    try {
      if (hexColor.startsWith('#') && hexColor.length == 9) {
        final a = int.parse(hexColor.substring(1, 3), radix: 16);
        final r = int.parse(hexColor.substring(3, 5), radix: 16);
        final g = int.parse(hexColor.substring(5, 7), radix: 16);
        final b = int.parse(hexColor.substring(7, 9), radix: 16);
        return Color.fromARGB(a, r, g, b);
      } else if (hexColor.startsWith('#') && hexColor.length == 7) {
        return Color(int.parse(hexColor.substring(1), radix: 16) + 0xFF000000);
      }
      return Colors.white;
    } catch (_) {
      return Colors.white;
    }
  }

  TextAlign _getTextAlign(String alignment) {
    switch (alignment) {
      case 'left':
        return TextAlign.left;
      case 'right':
        return TextAlign.right;
      case 'center':
      default:
        return TextAlign.center;
    }
  }

  Widget _buildStyledText(TextLayer layer) {
    final fillColor = _parseColor(layer.color);
    final highlightColor = _parseColor(kKaraokeHighlightHex);
    final activeWord = layer.hasKaraokeWords
        ? karaokeActiveWordIndex(layer.words, widget.playbackPositionMs)
        : null;
    final weight = layer.bold ? FontWeight.w700 : FontWeight.w400;
    final styleFlag = layer.italic ? FontStyle.italic : FontStyle.normal;
    final decoration = layer.underline
        ? TextDecoration.underline
        : TextDecoration.none;
    final shadows = layer.shadowEnabled
        ? <Shadow>[
            Shadow(
              color: _parseColor(
                layer.shadowColor,
              ).withValues(alpha: layer.shadowOpacity),
              blurRadius: layer.shadowBlur.toDouble(),
              offset: const Offset(0, 2),
            ),
          ]
        : null;
    final align = _getTextAlign(layer.alignment);
    final boxAlign = switch (layer.alignment) {
      'left' => Alignment.centerLeft,
      'right' => Alignment.centerRight,
      _ => Alignment.center,
    };
    // Cap wrap width only — do NOT force a full-screen box (breaks drag).
    final maxW = (widget.canvasSize.width * 0.9).clamp(80.0, 900.0);
    final fill = editorTextFontStyle(
      fontFamily: layer.fontFamily,
      fontSize: layer.fontSize.toDouble(),
      fontWeight: weight,
      fontStyle: styleFlag,
      color: fillColor,
      decoration: decoration,
      decorationColor: fillColor,
      shadows: shadows,
    );

    InlineSpan buildSpan(TextStyle style, {Color? Function(int index)? colorFor}) {
      if (!layer.hasKaraokeWords) {
        return TextSpan(text: layer.text, style: style);
      }
      final children = <InlineSpan>[];
      for (var i = 0; i < layer.words.length; i++) {
        if (i > 0) children.add(TextSpan(text: ' ', style: style));
        final wordStyle = colorFor == null
            ? style
            : style.copyWith(color: colorFor(i) ?? style.color);
        children.add(TextSpan(text: layer.words[i].text, style: wordStyle));
      }
      return TextSpan(children: children);
    }

    Widget buildLine(TextStyle style, {Color? Function(int index)? colorFor}) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: Text.rich(
          buildSpan(style, colorFor: colorFor),
          textAlign: align,
          softWrap: true,
        ),
      );
    }

    Color? fillColorFor(int index) {
      if (activeWord == null) return fillColor;
      return index == activeWord ? highlightColor : fillColor;
    }

    if (layer.strokeWidth <= 0) {
      return buildLine(fill, colorFor: fillColorFor);
    }

    final strokeColor = _parseColor(layer.strokeColor);
    if (strokeColor.a <= 0) {
      return buildLine(fill, colorFor: fillColorFor);
    }

    final stroke = editorTextFontStyle(
      fontFamily: layer.fontFamily,
      fontSize: layer.fontSize.toDouble(),
      fontWeight: weight,
      fontStyle: styleFlag,
      decoration: decoration,
      decorationColor: strokeColor,
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = layer.strokeWidth.toDouble()
        ..color = strokeColor,
    );

    return Stack(
      alignment: boxAlign,
      children: [
        buildLine(stroke),
        buildLine(fill, colorFor: fillColorFor),
      ],
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final demo = ref.read(textAnimationDemoProvider);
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
    final bg = _parseColor(layer.backgroundColor);
    final demo = ref.watch(textAnimationDemoProvider);
    final activeDemo = (demo != null && demo.layerId == widget.layer.id)
        ? demo
        : null;

    ref.listen<LayerAnimationDemo?>(textAnimationDemoProvider, (prev, next) {
      _syncDemoController(
        (next != null && next.layerId == widget.layer.id) ? next : null,
      );
    });

    return AnimatedBuilder(
      animation: Listenable.merge([_loopAnimationController, _demoController]),
      // Static text box: built once per State build, not on every loop tick.
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            key: _contentKey,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: bg.a > 0
                  ? bg
                  : (widget.isSelected
                        ? home.linkTextColor.withValues(alpha: 0.12)
                        : Colors.transparent),
              borderRadius: BorderRadius.circular(8),
              border: widget.isSelected
                  ? Border.all(color: home.linkTextColor, width: 2)
                  : null,
            ),
            child: _buildStyledText(layer),
          ),
          if (widget.isSelected && widget.onDelete != null)
            Positioned(
              top: -10,
              right: -10,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onDelete,
                child: Semantics(
                  label: layer.isCaption ? 'Delete caption' : 'Delete text',
                  button: true,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x66000000),
                          blurRadius: 4,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      builder: (context, content) {
        final inProgress = _easeOutCubic(_getInAnimationProgress(activeDemo));
        final outProgress = _easeInCubic(_getOutAnimationProgress(activeDemo));
        final loopValue = _getLoopAnimationValue(activeDemo);

        var animatedOpacity = layer.opacity;
        var animatedScale = layer.scale;
        var animatedOffset = Offset.zero;
        var animatedRotation = layer.rotation * math.pi / 180;
        var scaleX = 1.0;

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
          case 'flip':
            scaleX = (2 * inProgress - 1).abs().clamp(0.05, 1.0);
            animatedOpacity = layer.opacity * inProgress;
          case 'spin':
            animatedRotation += (1 - inProgress) * math.pi * 2;
            animatedOpacity = layer.opacity * inProgress;
          case 'typewriter':
            animatedOpacity = layer.opacity * inProgress;
            animatedScale = layer.scale * (0.92 + 0.08 * inProgress);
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
          case 'flip':
            scaleX *= (1 - outProgress).clamp(0.05, 1.0);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'spin':
            animatedRotation += outProgress * math.pi * 2;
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
          case 'wobble':
            animatedRotation += math.sin(loopValue * math.pi * 2) * 0.12;
          case 'spin':
            animatedRotation += loopValue * math.pi * 2;
          case 'none':
          default:
            break;
        }

        return Align(
          // No ±1 clamp — Alignment extrapolates fine past the edges, and
          // clamping here (plus in the drag handler below) was exactly
          // what made dragging stop dead at the canvas edge instead of
          // letting the text actually move off-canvas like the user drags
          // it.
          alignment: Alignment(layer.x, layer.y),
          // Hang text from the position point by alignment (screen-relative).
          child: FractionalTranslation(
            translation: Offset(switch (layer.alignment) {
              'left' => 0.5,
              'right' => -0.5,
              _ => 0.0,
            }, 0.0),
            child: Transform.translate(
              offset: animatedOffset,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTap,
                onScaleStart: (details) {
                  // Select on drag start (same as stickers) so first gesture moves.
                  widget.onTap();
                  final box =
                      _contentKey.currentContext?.findRenderObject();
                  final childSize =
                      box is RenderBox && box.hasSize ? box.size : Size.zero;
                  // Align(x, y) travels across (canvasSize - childSize) / 2.
                  // Using true travel (floored at 25% of half-canvas so very
                  // wide captions still drag smoothly without jumping) makes
                  // finger movement track 1:1 instead of feeling sluggish.
                  final travelX = math.max(
                    halfW * 0.25,
                    (widget.canvasSize.width - childSize.width) / 2,
                  );
                  final travelY = math.max(
                    halfH * 0.25,
                    (widget.canvasSize.height - childSize.height) / 2,
                  );
                  setState(() {
                    _dragLayer = layer;
                    _initialPosition = Offset(layer.x, layer.y);
                    _startDragPosition =
                        _resolveLocalPoint(details.focalPoint) ??
                        details.focalPoint;
                    _dragTravelX = travelX > 0 ? travelX : 1.0;
                    _dragTravelY = travelY > 0 ? travelY : 1.0;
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
                  setState(() {
                    _dragLayer = _dragLayer!.copyWith(
                      // Unbounded — see the comment on Align above.
                      x: _initialPosition.dx + delta.dx / _dragTravelX,
                      y: _initialPosition.dy + delta.dy / _dragTravelY,
                      scale: (_initialScale * details.scale).clamp(0.1, 5.0),
                      rotation:
                          (_initialRotation +
                                  details.rotation * (180 / math.pi))
                              .round(),
                    );
                  });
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
                    // Clamp only the position we COMMIT, not the live drag
                    // feedback above (which stays unbounded so the drag
                    // never feels like it stops dead at the edge). Without
                    // this, releasing text past the canvas edge left its
                    // Align box entirely outside the ancestor Stack's
                    // hit-testable area — Flutter only hit-tests within a
                    // RenderBox's own laid-out size, so the text became
                    // permanently untouchable (no tap/drag could ever
                    // reach it again).
                    widget.onUpdateLayer(
                      live.copyWith(
                        x: live.x.clamp(-1.0, 1.0),
                        y: live.y.clamp(-1.0, 1.0),
                      ),
                    );
                  }
                },
                child: Transform.rotate(
                  angle: animatedRotation,
                  child: Transform(
                    alignment: switch (layer.alignment) {
                      'left' => Alignment.centerLeft,
                      'right' => Alignment.centerRight,
                      _ => Alignment.center,
                    },
                    transform: Matrix4.diagonal3Values(
                      animatedScale * scaleX,
                      animatedScale,
                      1,
                    ),
                    child: Opacity(
                      opacity: animatedOpacity.clamp(0.0, 1.0),
                      child: content,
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
}
