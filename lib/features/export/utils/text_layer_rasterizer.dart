// Rasterizes text / emoji / static stickers into PNG bytes for PVE overlays.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../../editor/utils/text_fonts.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';

/// Result of painting a text-like overlay to a transparent PNG.
class RasterizedOverlay {
  const RasterizedOverlay({
    required this.pngBytes,
    required this.width,
    required this.height,
  });

  final Uint8List pngBytes;
  final int width;
  final int height;
}

/// Paints [layer] text into a PNG sized for [outputWidth]×[outputHeight].
Future<RasterizedOverlay?> rasterizeTextLayer({
  required TextLayer layer,
  required int outputWidth,
  required int outputHeight,
  required int canvasWidth,
  required int canvasHeight,
  double pixelRatio = 2.0,
}) async {
  final content = layer.text.trim();
  if (content.isEmpty) return null;

  await ensureEditorFontLoaded(layer.fontFamily);

  final scaleFactor = _scaleFactor(
    outputWidth: outputWidth,
    outputHeight: outputHeight,
    canvasWidth: canvasWidth,
    canvasHeight: canvasHeight,
  );
  final fontSize =
      (layer.fontSize * layer.scale * scaleFactor * pixelRatio).clamp(8.0, 512.0);
  final maxWidth = outputWidth * pixelRatio * 0.92;

  return _rasterizeParagraph(
    text: content,
    fontFamily: layer.fontFamily,
    fontSize: fontSize,
    maxWidth: maxWidth,
    color: _parseColor(layer.color, layer.opacity),
    background: _parseColor(layer.backgroundColor, 1),
    bold: layer.bold,
    italic: layer.italic,
    underline: layer.underline,
    align: _textAlign(layer.alignment),
    shadowEnabled: layer.shadowEnabled,
    shadowColor: _parseColor(layer.shadowColor, layer.shadowOpacity),
    shadowBlur: layer.shadowBlur * pixelRatio,
    strokeColor: _parseColor(layer.strokeColor, layer.opacity),
    strokeWidth: layer.strokeWidth * pixelRatio,
    padding: 12 * pixelRatio,
  );
}

/// Paints an emoji [StickerLayer] glyph to PNG.
Future<RasterizedOverlay?> rasterizeEmojiSticker({
  required StickerLayer layer,
  required int outputWidth,
  required int outputHeight,
  double pixelRatio = 2.0,
}) async {
  final glyph = layer.glyph?.trim();
  if (glyph == null || glyph.isEmpty) return null;

  final shortEdge = math.min(outputWidth, outputHeight).toDouble();
  final fontSize =
      (shortEdge * 0.12 * layer.scale * pixelRatio).clamp(16.0, 512.0);

  return _rasterizeParagraph(
    text: glyph,
    fontFamily: 'Roboto',
    fontSize: fontSize,
    maxWidth: shortEdge * pixelRatio * 0.5,
    color: ui.Color.fromRGBO(255, 255, 255, layer.opacity.clamp(0.0, 1.0)),
    background: const ui.Color(0x00000000),
    bold: false,
    italic: false,
    underline: false,
    align: ui.TextAlign.center,
    shadowEnabled: false,
    shadowColor: const ui.Color(0x00000000),
    shadowBlur: 0,
    strokeColor: const ui.Color(0x00000000),
    strokeWidth: 0,
    padding: 8 * pixelRatio,
  );
}

/// Rasterizes a static image sticker with [layer.opacity] baked in.
Future<RasterizedOverlay?> rasterizeImageSticker({
  required StickerLayer layer,
  required int outputWidth,
  required int outputHeight,
  double pixelRatio = 2.0,
}) async {
  final path = layer.sourcePath?.trim();
  // Animated content (GIF, Lottie) has no single frame that represents it
  // — same reasoning as the existing isGif skip below — so it's omitted
  // from static exports rather than baking in an arbitrary frame.
  if (path == null || path.isEmpty || layer.isGif || layer.isLottie) {
    return null;
  }

  ui.Image? decoded;
  try {
    late final Uint8List bytes;
    if (path.startsWith('http://') || path.startsWith('https://')) {
      final request = await HttpClient().getUrl(Uri.parse(path));
      final response = await request.close();
      bytes = await consolidateHttpClientResponseBytes(response);
    } else if (path.startsWith('assets/')) {
      return null; // Asset stickers should be emoji in catalog.
    } else {
      bytes = await File(path).readAsBytes();
    }
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    decoded = frame.image;
  } catch (_) {
    decoded?.dispose();
    return null;
  }

  final shortEdge = math.min(outputWidth, outputHeight).toDouble();
  final display = (shortEdge * 0.15 * layer.scale * pixelRatio)
      .clamp(16.0, shortEdge * pixelRatio);
  final srcW = decoded.width.toDouble();
  final srcH = decoded.height.toDouble();
  final aspect = srcW / math.max(srcH, 1);
  final dstW = aspect >= 1 ? display : display * aspect;
  final dstH = aspect >= 1 ? display / aspect : display;
  final pad = 4.0 * pixelRatio;
  final width = (dstW + pad * 2).ceil().clamp(1, 4096);
  final height = (dstH + pad * 2).ceil().clamp(1, 4096);

  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  final paint = ui.Paint()
    ..filterQuality = ui.FilterQuality.medium
    ..color = ui.Color.fromRGBO(255, 255, 255, layer.opacity.clamp(0.0, 1.0));
  canvas.drawImageRect(
    decoded,
    ui.Rect.fromLTWH(0, 0, srcW, srcH),
    ui.Rect.fromLTWH(pad, pad, dstW, dstH),
    paint,
  );
  decoded.dispose();

  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  if (byteData == null) return null;
  return RasterizedOverlay(
    pngBytes: byteData.buffer.asUint8List(),
    width: width,
    height: height,
  );
}

double _scaleFactor({
  required int outputWidth,
  required int outputHeight,
  required int canvasWidth,
  required int canvasHeight,
}) {
  final canvasShort = math.max(1, math.min(canvasWidth, canvasHeight));
  final outShort = math.min(outputWidth, outputHeight).toDouble();
  return outShort / canvasShort;
}

ui.TextAlign _textAlign(String alignment) {
  return switch (alignment) {
    'center' => ui.TextAlign.center,
    'right' => ui.TextAlign.right,
    _ => ui.TextAlign.left,
  };
}

ui.Color _parseColor(String hex, double opacity) {
  var value = hex.trim();
  if (value.startsWith('#')) value = value.substring(1);
  if (value.length == 6) value = 'FF$value';
  if (value.length != 8) {
    return ui.Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0));
  }
  final argb = int.tryParse(value, radix: 16) ?? 0xFFFFFFFF;
  final a = ((argb >> 24) & 0xFF) / 255.0 * opacity.clamp(0.0, 1.0);
  final r = (argb >> 16) & 0xFF;
  final g = (argb >> 8) & 0xFF;
  final b = argb & 0xFF;
  return ui.Color.fromRGBO(r, g, b, a.clamp(0.0, 1.0));
}

Future<RasterizedOverlay?> _rasterizeParagraph({
  required String text,
  required String fontFamily,
  required double fontSize,
  required double maxWidth,
  required ui.Color color,
  required ui.Color background,
  required bool bold,
  required bool italic,
  required bool underline,
  required ui.TextAlign align,
  required bool shadowEnabled,
  required ui.Color shadowColor,
  required double shadowBlur,
  required ui.Color strokeColor,
  required double strokeWidth,
  required double padding,
}) async {
  final font = editorUiFontFamily(fontFamily);
  final style = ui.TextStyle(
    color: color,
    fontSize: fontSize,
    fontFamily: font.fontFamily,
    fontFamilyFallback: font.fontFamilyFallback,
    fontWeight: bold ? ui.FontWeight.w700 : ui.FontWeight.w400,
    fontStyle: italic ? ui.FontStyle.italic : ui.FontStyle.normal,
    decoration:
        underline ? ui.TextDecoration.underline : ui.TextDecoration.none,
    decorationColor: color,
    shadows: shadowEnabled
        ? [
            ui.Shadow(
              color: shadowColor,
              blurRadius: shadowBlur,
              offset: const ui.Offset(0, 2),
            ),
          ]
        : null,
  );

  final builder = ui.ParagraphBuilder(
    ui.ParagraphStyle(
      textAlign: align,
      maxLines: 12,
    ),
  )
    ..pushStyle(style)
    ..addText(text);
  final paragraph = builder.build()
    ..layout(ui.ParagraphConstraints(width: maxWidth));

  final textW = paragraph.maxIntrinsicWidth.clamp(1.0, maxWidth);
  final textH = paragraph.height.clamp(1.0, 4096.0);
  final width = (textW + padding * 2).ceil().clamp(1, 4096);
  final height = (textH + padding * 2).ceil().clamp(1, 4096);

  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);

  if (background.a > 0) {
    final bgPaint = ui.Paint()..color = background;
    canvas.drawRRect(
      ui.RRect.fromRectAndRadius(
        ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        const ui.Radius.circular(8),
      ),
      bgPaint,
    );
  }

  if (strokeWidth > 0 && strokeColor.a > 0) {
    final strokeStyle = ui.TextStyle(
      fontSize: fontSize,
      fontFamily: font.fontFamily,
      fontFamilyFallback: font.fontFamilyFallback,
      fontWeight: bold ? ui.FontWeight.w700 : ui.FontWeight.w400,
      fontStyle: italic ? ui.FontStyle.italic : ui.FontStyle.normal,
      foreground: ui.Paint()
        ..style = ui.PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..color = strokeColor,
    );
    final strokeBuilder = ui.ParagraphBuilder(
      ui.ParagraphStyle(textAlign: align, maxLines: 12),
    )
      ..pushStyle(strokeStyle)
      ..addText(text);
    final strokeParagraph = strokeBuilder.build()
      ..layout(ui.ParagraphConstraints(width: maxWidth));
    canvas.drawParagraph(strokeParagraph, ui.Offset(padding, padding));
  }

  canvas.drawParagraph(paragraph, ui.Offset(padding, padding));

  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  if (byteData == null) return null;
  return RasterizedOverlay(
    pngBytes: byteData.buffer.asUint8List(),
    width: width,
    height: height,
  );
}
