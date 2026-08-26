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
