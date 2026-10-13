// Static-image content labeling powered by ML Kit — suggests hashtags for
// sharing a photo based on what's actually in it ("beach", "dog", "sunset"),
// instead of the user having to think of tags themselves.

import 'package:google_mlkit_image_labeling/google_mlkit_image_labeling.dart';

class NoLabelsFoundException implements Exception {
  @override
  String toString() => 'Could not identify anything in this photo.';
}

class ImageLabelingProcessor {
  ImageLabelingProcessor._();

  static final _labeler = ImageLabeler(
    options: ImageLabelerOptions(confidenceThreshold: 0.6),
  );

  /// Labels [sourcePath] and returns hashtag-style strings, most confident
  /// first. Throws [NoLabelsFoundException] if nothing cleared the
  /// confidence threshold.
  static Future<List<String>> suggestHashtags(String sourcePath) async {
    final labels = await _labeler.processImage(
      InputImage.fromFilePath(sourcePath),
    );
    if (labels.isEmpty) throw NoLabelsFoundException();

    labels.sort((a, b) => b.confidence.compareTo(a.confidence));
    return [
      for (final label in labels)
        '#${label.label.replaceAll(RegExp(r'\s+'), '').toLowerCase()}',
    ];
  }

  /// Raw lowercase label set for [sourcePath] (no hashtag formatting,
  /// confidence already filtered by the labeler's own threshold) — used to
  /// compare two photos' content, e.g. for the Collage editor's smart
  /// cell-ordering suggestion. Empty (not thrown) if nothing was detected,
  /// since "no content in common" is itself a meaningful comparison result
  /// rather than an error here.
  static Future<Set<String>> labelSet(String sourcePath) async {
    try {
      final labels = await _labeler.processImage(
        InputImage.fromFilePath(sourcePath),
      );
      return {for (final label in labels) label.label.toLowerCase()};
    } catch (_) {
      return const {};
    }
  }

  static Future<void> dispose() => _labeler.close();
}
