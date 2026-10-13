// Lightweight compositing wrapper — Flutter [BlendMode], no extra packages.

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../projects/models/sticker_layer.dart';

/// Maps [StickerBlendMode] onto Flutter canvas blend modes.
BlendMode stickerCanvasBlendMode(StickerBlendMode mode) {
  switch (mode) {
    case StickerBlendMode.normal:
      return BlendMode.srcOver;
    case StickerBlendMode.screen:
      return BlendMode.screen;
    case StickerBlendMode.multiply:
      return BlendMode.multiply;
    case StickerBlendMode.overlay:
      return BlendMode.overlay;
  }
}

/// Composites [child] onto the backdrop using [blendMode].
class StickerBlendLayer extends SingleChildRenderObjectWidget {
  /// Creates a blend wrapper for a sticker.
  const StickerBlendLayer({
    super.key,
    required this.blendMode,
    required Widget super.child,
  });

  /// Saved sticker blend mode.
  final StickerBlendMode blendMode;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return RenderStickerBlendLayer(stickerCanvasBlendMode(blendMode));
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderStickerBlendLayer renderObject,
  ) {
    renderObject.blendMode = stickerCanvasBlendMode(blendMode);
  }
}

/// Composites [child] onto whatever is already painted beneath it (earlier
/// siblings in the same Stack/canvas) using a raw [BlendMode] directly —
/// the generic version of [StickerBlendLayer], for callers (e.g. AI
/// Blend's freestyle items) that already carry a [BlendMode] rather than
/// the sticker-specific [StickerBlendMode] enum. Same cheap
/// `saveLayer`-on-paint technique, so this is real-time/live, not an
/// export-only effect.
class BlendCompositeLayer extends SingleChildRenderObjectWidget {
  /// Creates a blend wrapper for any layer.
  const BlendCompositeLayer({
    super.key,
    required this.blendMode,
    required Widget super.child,
  });

  final BlendMode blendMode;

  @override
  RenderObject createRenderObject(BuildContext context) {
    return RenderStickerBlendLayer(blendMode);
  }

  @override
  void updateRenderObject(
    BuildContext context,
    RenderStickerBlendLayer renderObject,
  ) {
    renderObject.blendMode = blendMode;
  }
}

/// Paints the child into a save-layer so [BlendMode] applies against the video.
class RenderStickerBlendLayer extends RenderProxyBox {
  /// Creates a blend render object.
  RenderStickerBlendLayer(this._blendMode);

  BlendMode _blendMode;

  /// Canvas blend mode used when the layer is restored.
  set blendMode(BlendMode value) {
    if (_blendMode == value) return;
    _blendMode = value;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => _blendMode != BlendMode.srcOver;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_blendMode == BlendMode.srcOver) {
      super.paint(context, offset);
      return;
    }
    context.canvas.saveLayer(
      offset & size,
      Paint()..blendMode = _blendMode,
    );
    super.paint(context, offset);
    context.canvas.restore();
  }
}
