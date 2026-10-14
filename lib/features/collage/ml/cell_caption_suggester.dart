// Suggests a one-line caption per collage cell by combining two ML Kit
// processors already built for the Photo editor: OCR first (if the photo
// itself has text — a sign, a quote, a screenshot — that's almost always
// the better caption), falling back to image labeling ("A photo of dog")
// when there's no text to read.

import 'dart:io';
import 'dart:ui' as ui;

import '../../photo/ml/image_labeling_processor.dart';
import '../../photo/ml/text_scan_processor.dart';

/// Longest OCR'd text block, or a label-based fallback caption, for
/// [sourcePath]. Null if neither processor found anything usable.
Future<String?> suggestCellCaption(String sourcePath) async {
  int width;
  int height;
  try {
    final bytes = await File(sourcePath).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    width = frame.image.width;
    height = frame.image.height;
    frame.image.dispose();
  } catch (_) {
    return null;
  }

  try {
    final blocks = await TextScanProcessor.scan(
      sourcePath: sourcePath,
      imageWidth: width,
      imageHeight: height,
    );
    final longest = blocks.reduce(
      (a, b) => a.text.length >= b.text.length ? a : b,
    );
    final text = longest.text.trim();
    if (text.isNotEmpty) {
      return text.length > 60 ? '${text.substring(0, 57)}...' : text;
    }
  } catch (_) {
    // Falls through to image labeling below.
  }

  try {
    final tags = await ImageLabelingProcessor.suggestHashtags(sourcePath);
    if (tags.isEmpty) return null;
    final label = tags.first.replaceFirst('#', '');
    if (label.isEmpty) return null;
    return 'A photo of $label';
  } catch (_) {
    return null;
  }
}
