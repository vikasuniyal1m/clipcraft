// Rasterizes text / emoji / static stickers into PNG bytes for PVE overlays.

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show BoxFit;
import 'package:flutter/services.dart' show rootBundle;
import 'package:lottie/lottie.dart';

import '../../editor/models/caption_word.dart';
import '../../editor/utils/text_fonts.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';

/// Logical px the editor preview draws an emoji sticker at.
const double kPreviewEmojiFontSize = 48;

/// Logical px of the square box image/GIF/Lottie stickers fit into in the
/// editor preview.
const double kPreviewStickerImageSize = 72;

/// Logical px of the sticker hit box in the editor preview (centres stickers).
const double kPreviewStickerBoxSize = 88;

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
///
/// When [activeWordIndex] is set and [layer] has karaoke words, the matching
/// word is painted in [kKaraokeHighlightHex].
Future<RasterizedOverlay?> rasterizeTextLayer({
  required TextLayer layer,
  required int outputWidth,
  required int outputHeight,
  required int canvasWidth,
  required int canvasHeight,
  double pixelRatio = 2.0,
  double? previewScale,
  int? activeWordIndex,
}) async {
  final content = layer.text.trim();
  if (content.isEmpty && layer.words.isEmpty) return null;

  await ensureEditorFontLoaded(
    layer.fontFamily,
    weight: layer.bold ? ui.FontWeight.w700 : ui.FontWeight.w400,
    style: layer.italic ? ui.FontStyle.italic : ui.FontStyle.normal,
  );

  // [previewScale] = output px per preview px. With it, size, wrap width,
  // padding, stroke and shadow reproduce the on-screen text 1:1.
  final matchPreview = previewScale != null;
  final scaleFactor = previewScale ??
      _scaleFactor(
        outputWidth: outputWidth,
        outputHeight: outputHeight,
        canvasWidth: canvasWidth,
        canvasHeight: canvasHeight,
      );
  final fullScale = scaleFactor * layer.scale;
  final fontSize = (layer.fontSize * fullScale * pixelRatio)
      .clamp(8.0, matchPreview ? 1536.0 : 512.0);
  final maxWidth = matchPreview
      ? outputWidth * 0.9 * layer.scale * pixelRatio
      : outputWidth * pixelRatio * 0.92;
  final detailScale = matchPreview ? fullScale : 1.0;

  final fillColor = _parseColor(layer.color, layer.opacity);
  final highlight = _parseColor(kKaraokeHighlightHex, layer.opacity);
  final karaoke = layer.hasKaraokeWords && activeWordIndex != null;

  return _rasterizeParagraph(
    text: content.isEmpty
        ? layer.words.map((w) => w.text).join(' ')
        : content,
    fontFamily: layer.fontFamily,
    fontSize: fontSize,
    maxWidth: maxWidth,
    color: fillColor,
    background: _parseColor(layer.backgroundColor, 1),
    bold: layer.bold,
    italic: layer.italic,
    underline: layer.underline,
    align: _textAlign(layer.alignment),
    shadowEnabled: layer.shadowEnabled,
    shadowColor: _parseColor(layer.shadowColor, layer.shadowOpacity),
    shadowBlur: layer.shadowBlur * pixelRatio * detailScale,
    strokeColor: _parseColor(layer.strokeColor, layer.opacity),
    strokeWidth: layer.strokeWidth * pixelRatio * detailScale,
    padding: 12 * pixelRatio * detailScale,
    paddingY: matchPreview ? 6 * pixelRatio * detailScale : null,
    karaokeWords: karaoke ? layer.words : null,
    activeWordIndex: karaoke ? activeWordIndex : null,
    highlightColor: highlight,
  );
}

/// Paints an emoji [StickerLayer] glyph to PNG.
Future<RasterizedOverlay?> rasterizeEmojiSticker({
  required StickerLayer layer,
  required int outputWidth,
  required int outputHeight,
  double pixelRatio = 2.0,
  double? previewScale,
}) async {
  final glyph = layer.glyph?.trim();
  if (glyph == null || glyph.isEmpty) return null;

  final shortEdge = math.min(outputWidth, outputHeight).toDouble();
  // The editor draws emoji at 48 logical px; [previewScale] maps that to
  // output px so the export matches what was on screen.
  final fontSize = previewScale != null
      ? (kPreviewEmojiFontSize * previewScale * layer.scale * pixelRatio)
          .clamp(16.0, 1536.0)
      : (shortEdge * 0.12 * layer.scale * pixelRatio).clamp(16.0, 512.0);

  return _rasterizeParagraph(
    text: glyph,
    fontFamily: 'Roboto',
    fontSize: fontSize,
    maxWidth: previewScale != null
        ? fontSize * 3
        : shortEdge * pixelRatio * 0.5,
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
///
/// When [allowAnimatedFirstFrame] is true (static PNG exports: photo,
/// collage, freestyle), decodes frame 0 of GIF stickers instead of skipping.
Future<RasterizedOverlay?> rasterizeImageSticker({
  required StickerLayer layer,
  required int outputWidth,
  required int outputHeight,
  double pixelRatio = 2.0,
  bool allowAnimatedFirstFrame = false,
  double? previewScale,
}) async {
  final path = layer.sourcePath?.trim();
  if (path == null ||
      path.isEmpty ||
      layer.isLottie ||
      (layer.isGif && !allowAnimatedFirstFrame)) {
    return null;
  }

  ui.Image? decoded;
  try {
    late final Uint8List bytes;
    if (path.startsWith('http://') || path.startsWith('https://')) {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 10);
      try {
        final request = await client
            .getUrl(Uri.parse(path))
            .timeout(const Duration(seconds: 15));
        final response = await request.close().timeout(
              const Duration(seconds: 20),
            );
        bytes = await consolidateHttpClientResponseBytes(response);
      } finally {
        client.close(force: true);
      }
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
  final display = previewScale != null
      ? (kPreviewStickerImageSize * previewScale * layer.scale * pixelRatio)
          .clamp(16.0, 3800.0)
      : (shortEdge * 0.15 * layer.scale * pixelRatio)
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

/// Renders a single crisp frame of a Lottie [StickerLayer] to PNG for static
/// exports (photo, collage, freestyle), respecting [layer.scale] and opacity.
Future<RasterizedOverlay?> rasterizeLottieSticker({
  required StickerLayer layer,
  required int outputWidth,
  required int outputHeight,
  double pixelRatio = 2.0,
  double? previewScale,
}) async {
  final assetPath = layer.lottieAssetPath?.trim();
  if (assetPath == null || assetPath.isEmpty) return null;

  try {
    final data = await rootBundle.load(assetPath);
    final composition = await LottieComposition.fromBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    final drawable = LottieDrawable(composition)..setProgress(0.25);

    final shortEdge = math.min(outputWidth, outputHeight).toDouble();
    final display = previewScale != null
        ? (kPreviewStickerImageSize * previewScale * layer.scale * pixelRatio)
            .clamp(16.0, 3800.0)
        : (shortEdge * 0.15 * layer.scale * pixelRatio)
            .clamp(16.0, shortEdge * pixelRatio);
    final pad = 4.0 * pixelRatio;
    final size = (display + pad * 2).ceil().clamp(1, 4096);
    final drawRect = ui.Rect.fromLTWH(pad, pad, display, display);

    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final opacity = layer.opacity.clamp(0.0, 1.0);
    if (opacity < 1.0) {
      canvas.saveLayer(
        ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
        ui.Paint()..color = ui.Color.fromRGBO(255, 255, 255, opacity),
      );
    }
    drawable.draw(canvas, drawRect, fit: BoxFit.contain);
    if (opacity < 1.0) {
      canvas.restore();
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(size, size);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    if (byteData == null) return null;
    return RasterizedOverlay(
      pngBytes: byteData.buffer.asUint8List(),
      width: size,
      height: size,
    );
  } catch (_) {
    return null;
  }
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
  double? paddingY,
  List<CaptionWord>? karaokeWords,
  int? activeWordIndex,
  ui.Color? highlightColor,
}) async {
  final padY = paddingY ?? padding;
  final font = editorUiFontFamily(
    fontFamily,
    weight: bold ? ui.FontWeight.w700 : ui.FontWeight.w400,
    style: italic ? ui.FontStyle.italic : ui.FontStyle.normal,
  );
  final weight = bold ? ui.FontWeight.w700 : ui.FontWeight.w400;
  final styleFlag = italic ? ui.FontStyle.italic : ui.FontStyle.normal;
  final decoration =
      underline ? ui.TextDecoration.underline : ui.TextDecoration.none;
  final shadows = shadowEnabled
      ? [
          ui.Shadow(
            color: shadowColor,
            blurRadius: shadowBlur,
            offset: const ui.Offset(0, 2),
          ),
        ]
      : null;

  ui.TextStyle baseStyle(ui.Color c) => ui.TextStyle(
        color: c,
        fontSize: fontSize,
        fontFamily: font.fontFamily,
        fontFamilyFallback: font.fontFamilyFallback,
        fontWeight: weight,
        fontStyle: styleFlag,
        decoration: decoration,
        decorationColor: c,
        shadows: shadows,
      );

  void pushKaraokeText(
    ui.ParagraphBuilder builder, {
    required ui.Color inactive,
    required ui.Color? active,
  }) {
    final words = karaokeWords!;
    for (var i = 0; i < words.length; i++) {
      if (i > 0) {
        builder
          ..pushStyle(baseStyle(inactive))
          ..addText(' ')
          ..pop();
      }
      final isActive = activeWordIndex != null && i == activeWordIndex;
      builder
        ..pushStyle(baseStyle(isActive ? (active ?? inactive) : inactive))
        ..addText(words[i].text)
        ..pop();
    }
  }

  final builder = ui.ParagraphBuilder(
    ui.ParagraphStyle(
      textAlign: align,
      maxLines: 12,
    ),
  );
  if (karaokeWords != null && karaokeWords.isNotEmpty) {
    pushKaraokeText(
      builder,
      inactive: color,
      active: highlightColor,
    );
  } else {
    builder
      ..pushStyle(baseStyle(color))
      ..addText(text);
  }
  final paragraph = builder.build()
    ..layout(ui.ParagraphConstraints(width: maxWidth));

  // Aligned text is placed within the layout width, so lay out again at the
  // measured width or centered/right text lands outside the cropped bitmap.
  final layoutW =
      paragraph.maxIntrinsicWidth.clamp(1.0, maxWidth).ceilToDouble();
  paragraph.layout(ui.ParagraphConstraints(width: layoutW));

  final textW = layoutW;
  final textH = paragraph.height.clamp(1.0, 4096.0);
  final width = (textW + padding * 2).ceil().clamp(1, 4096);
  final height = (textH + padY * 2).ceil().clamp(1, 4096);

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
    final strokePaint = ui.Paint()
      ..style = ui.PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = strokeColor;
    final strokeStyle = ui.TextStyle(
      fontSize: fontSize,
      fontFamily: font.fontFamily,
      fontFamilyFallback: font.fontFamilyFallback,
      fontWeight: weight,
      fontStyle: styleFlag,
      foreground: strokePaint,
    );
    final strokeBuilder = ui.ParagraphBuilder(
      ui.ParagraphStyle(textAlign: align, maxLines: 12),
    );
    if (karaokeWords != null && karaokeWords.isNotEmpty) {
      for (var i = 0; i < karaokeWords.length; i++) {
        if (i > 0) {
          strokeBuilder
            ..pushStyle(strokeStyle)
            ..addText(' ')
            ..pop();
        }
        strokeBuilder
          ..pushStyle(strokeStyle)
          ..addText(karaokeWords[i].text)
          ..pop();
      }
    } else {
      strokeBuilder
        ..pushStyle(strokeStyle)
        ..addText(text);
    }
    final strokeParagraph = strokeBuilder.build()
      ..layout(ui.ParagraphConstraints(width: layoutW));
    canvas.drawParagraph(strokeParagraph, ui.Offset(padding, padY));
  }

  canvas.drawParagraph(paragraph, ui.Offset(padding, padY));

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
