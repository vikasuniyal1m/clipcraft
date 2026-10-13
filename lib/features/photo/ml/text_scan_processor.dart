// Static-image text recognition (OCR) powered by ML Kit — scans a photo
// for text blocks so the editor can drop them in as editable text layers,
// instead of the user retyping a quote/sign/caption they photographed.

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class ScannedTextBlock {
  const ScannedTextBlock({
    required this.text,
    required this.centerXFraction,
    required this.centerYFraction,
  });

  final String text;

  /// Block's center, as a fraction (0..1) of the source image's width.
  final double centerXFraction;

  /// Block's center, as a fraction (0..1) of the source image's height.
  final double centerYFraction;
}

class NoTextFoundException implements Exception {
  @override
  String toString() => 'No text found in the photo.';
}

class TextScanProcessor {
  TextScanProcessor._();

  static final _recognizer = TextRecognizer();

  /// Scans [sourcePath] for text and returns one [ScannedTextBlock] per
  /// detected block, in reading order (top-to-bottom as ML Kit returns
  /// them). Throws [NoTextFoundException] if nothing was detected.
  static Future<List<ScannedTextBlock>> scan({
    required String sourcePath,
    required int imageWidth,
    required int imageHeight,
  }) async {
    final result = await _recognizer.processImage(
      InputImage.fromFilePath(sourcePath),
    );
    if (result.blocks.isEmpty) throw NoTextFoundException();

    return [
      for (final block in result.blocks)
        ScannedTextBlock(
          text: block.text,
          centerXFraction: block.boundingBox.center.dx / imageWidth,
          centerYFraction: block.boundingBox.center.dy / imageHeight,
        ),
    ];
  }

  static Future<void> dispose() => _recognizer.close();
}
