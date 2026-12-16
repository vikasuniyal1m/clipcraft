// Generates a clean, natural collage caption from on-device OCR + image
// labeling while filtering out watermarks ("Meta AI", camera stamps) and
// noisy low-level body-part/clothing tags ("hand", "hair", "jeans").

import 'dart:io';
import 'dart:ui' as ui;

import '../../photo/ml/image_labeling_processor.dart';
import '../../photo/ml/text_scan_processor.dart';

/// Raw ML Kit labels that describe body parts, clothing fragments, or generic
/// room/UI noise rather than a meaningful scene or mood.
const Set<String> _kNoisyVisionLabels = {
  'hand',
  'hair',
  'jeans',
  'denim',
  'skin',
  'flesh',
  'eyelash',
  'eyebrow',
  'beard',
  'mustache',
  'facial hair',
  'chin',
  'jaw',
  'forehead',
  'cheek',
  'lip',
  'mouth',
  'nose',
  'ear',
  'eye',
  'neck',
  'throat',
  'shoulder',
  'arm',
  'elbow',
  'wrist',
  'finger',
  'thumb',
  'leg',
  'knee',
  'ankle',
  'foot',
  'waist',
  'chest',
  'joint',
  'muscle',
  'sleeve',
  'collar',
  'shirt',
  't-shirt',
  'tshirt',
  'plaid',
  'pattern',
  'pants',
  'trousers',
  'jacket',
  'coat',
  'sweater',
  'hoodie',
  'clothing',
  'apparel',
  'textile',
  'fabric',
  'footwear',
  'shoe',
  'room',
  'wall',
  'floor',
  'ceiling',
  'door',
  'window',
  'furniture',
  'bed',
  'bedding',
  'linens',
  'interior',
  'screenshot',
  'font',
  'text',
  'product',
  'brand',
  'logo',
  'gadget',
  'mobile phone',
  'phone',
  'smartphone',
  'electronics',
  'human',
  'person',
  'people',
  'man',
  'woman',
  'boy',
  'girl',
  'head',
  'face',
  'flash photography',
  'photography',
  'snapshot',
  'photo',
  'image',
  'picture',
};

/// Watermarks, AI badges, and app-chrome strings that OCR frequently picks up
/// from screenshots or AI-generated photos and should never become captions.
const List<String> _kBlockedOcrSubstrings = [
  'meta ai',
  'chatgpt',
  'openai',
  'gemini',
  'midjourney',
  'dall-e',
  'shot on',
  'watermark',
  'shutterstock',
  'getty images',
  'istock',
  'alamy',
  'tiktok',
  'instagram',
  'snapchat',
  'whatsapp',
  'app services',
  'pasted from',
  'clipboard',
];

/// Curated natural phrases for common high-level scene/mood labels.
const Map<String, String> _kScenePhrases = {
  'sunset': 'Golden Hour Vibes',
  'sunrise': 'Chasing the Sunrise',
  'beach': 'Beach Day Memories',
  'ocean': 'Ocean Breeze',
  'sea': 'By the Sea',
  'mountain': 'Mountain Views',
  'forest': 'Into the Woods',
  'nature': 'Out in Nature',
  'sky': 'Under Open Skies',
  'cloud': 'Head in the Clouds',
  'flower': 'In Full Bloom',
  'garden': 'Garden Stroll',
  'dog': 'Best Friend Moments',
  'puppy': 'Best Friend Moments',
  'cat': 'Cozy Cat Moments',
  'pet': 'Best Friend Moments',
  'food': 'Good Food, Good Mood',
  'coffee': 'Coffee Break',
  'dessert': 'Sweet Moments',
  'restaurant': 'Table for Memories',
  'city': 'City Moments',
  'street': 'Street Stories',
  'night': 'After Dark',
  'party': 'Good Times',
  'concert': 'Live the Moment',
  'music': 'Good Vibes Only',
  'travel': 'Wanderlust',
  'vacation': 'Vacation Mode',
  'car': 'On the Road',
  'sport': 'Game On',
  'fitness': 'Stronger Every Day',
  'wedding': 'Forever Starts Here',
  'birthday': 'Cheers to Today',
  'smile': 'All Smiles',
  'portrait': 'Captured Moments',
  'selfie': 'Main Character Energy',
};

/// Returns true if [raw] looks like an AI watermark, camera stamp, UI toast,
/// pure timestamp/digits, or unusable fragment.
bool isNoisyWatermarkOrUiText(String raw) {
  final trimmed = raw.trim();
  if (trimmed.length < 4) return true;
  final lower = trimmed.toLowerCase();
  for (final blocked in _kBlockedOcrSubstrings) {
    if (lower.contains(blocked)) return true;
  }
  // Drop strings with no letters (timestamps, battery %, numbers).
  if (!RegExp(r'[a-zA-Z]').hasMatch(trimmed)) return true;
  // Drop single-word short OCR noise (usually a logo or badge).
  final words = trimmed.split(RegExp(r'\s+'));
  if (words.length == 1 && trimmed.length < 8) return true;
  return false;
}

/// Strips raw prompt templates like `"A photo of ..."` and normalizes spacing.
String cleanCaptionText(String raw) {
  var text = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  text = text.replaceFirst(
    RegExp(r'^(a\s+photo\s+of|an\s+image\s+of|a\s+picture\s+of|photo\s+of)\s+',
        caseSensitive: false),
    '',
  );
  text = text.replaceFirst(RegExp(r'^#+'), '').replaceAll('_', ' ').trim();
  if (text.isEmpty) return '';
  if (text.length > 48) {
    final cut = text.substring(0, 45);
    final lastSpace = cut.lastIndexOf(' ');
    final trimmed = lastSpace >= 20 ? cut.substring(0, lastSpace) : cut;
    text = '${trimmed.trimRight()}...';
  }
  return text;
}

/// Deduplicates and sanitizes raw vision labels across multiple photos,
/// removing raw prompt prefixes, watermarks, and noisy body-part/clothing tags.
List<String> sanitizeVisionLabels(Iterable<String> rawLabels) {
  final seen = <String>{};
  final cleaned = <String>[];
  for (final raw in rawLabels) {
    final norm = cleanCaptionText(raw).toLowerCase();
    if (norm.isEmpty || _kNoisyVisionLabels.contains(norm)) continue;
    if (_kBlockedOcrSubstrings.any(norm.contains)) continue;
    if (seen.add(norm)) {
      cleaned.add(norm);
    }
  }
  return cleaned;
}

String _toTitleCase(String input) {
  return input
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
      .join(' ');
}

/// Pure, unit-testable caption composer: turns raw OCR snippets and ML Kit
/// vision labels into a single concise, natural caption (never `"A photo of
/// hand"` or `"Meta AI"`).
String buildNaturalCollageCaption(
  List<String> rawLabels, {
  List<String> ocrSnippets = const [],
}) {
  // 1. Prefer a clean, genuine OCR quote/sign (2+ words, not a watermark).
  String? bestOcr;
  for (final snippet in ocrSnippets) {
    if (isNoisyWatermarkOrUiText(snippet)) continue;
    final cleaned = cleanCaptionText(snippet);
    if (cleaned.isEmpty) continue;
    if (bestOcr == null || cleaned.length > bestOcr.length) {
      bestOcr = cleaned;
    }
  }
  if (bestOcr != null) return bestOcr;

  // 2. Score meaningful scene/mood labels across all collage photos.
  final counts = <String, int>{};
  for (final raw in rawLabels) {
    final cleaned = cleanCaptionText(raw).toLowerCase();
    if (cleaned.isEmpty || _kNoisyVisionLabels.contains(cleaned)) continue;
    counts[cleaned] = (counts[cleaned] ?? 0) + 1;
  }

  if (counts.isEmpty) {
    return 'Captured Moments';
  }

  final ranked = counts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));

  for (final entry in ranked) {
    final phrase = _kScenePhrases[entry.key];
    if (phrase != null) return phrase;
  }

  if (ranked.length >= 2) {
    return '${_toTitleCase(ranked[0].key)} & ${_toTitleCase(ranked[1].key)}';
  }
  return '${_toTitleCase(ranked.first.key)} Moments';
}

Future<(int, int)?> _readImageSize(String sourcePath) async {
  try {
    final file = File(sourcePath);
    if (!file.existsSync()) return null;
    final bytes = await file.readAsBytes();
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      try {
        return (descriptor.width, descriptor.height);
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  } catch (_) {
    return null;
  }
}

/// Extracts sanitized, deduplicated OCR snippets and vision labels from all
/// collage [sourcePaths] in one pass so both offline caption synthesis and
/// cloud LLM story generation share clean, noise-free hints.
Future<({List<String> labels, List<String> ocrSnippets})>
    collectCollageVisionHints(List<String> sourcePaths) async {
  final ocrSnippets = <String>[];
  final labels = <String>[];

  for (final path in sourcePaths) {
    final size = await _readImageSize(path);
    if (size != null && size.$1 > 0 && size.$2 > 0) {
      try {
        final blocks = await TextScanProcessor.scan(
          sourcePath: path,
          imageWidth: size.$1,
          imageHeight: size.$2,
        );
        for (final block in blocks) {
          final text = block.text.trim();
          if (text.isNotEmpty && !isNoisyWatermarkOrUiText(text)) {
            ocrSnippets.add(text);
          }
        }
      } catch (_) {
        // Ignore OCR failures; fall back to vision labels.
      }
    }

    try {
      final tags = await ImageLabelingProcessor.suggestHashtags(path);
      for (final tag in tags) {
        final cleaned = tag.replaceFirst('#', '').trim();
        if (cleaned.isNotEmpty) labels.add(cleaned);
      }
    } catch (_) {
      // Ignore labeling failures; safe fallback handles empty labels.
    }
  }

  return (
    labels: sanitizeVisionLabels(labels),
    ocrSnippets: ocrSnippets,
  );
}

/// Suggests a single clean, natural caption for an entire collage by analyzing
/// all placed [sourcePaths] (OCR + vision labels) and filtering out noise.
Future<String> suggestCollageCaption(List<String> sourcePaths) async {
  final hints = await collectCollageVisionHints(sourcePaths);
  return buildNaturalCollageCaption(
    hints.labels,
    ocrSnippets: hints.ocrSnippets,
  );
}

/// Clean single-photo caption helper (delegates to [suggestCollageCaption]).
Future<String?> suggestCellCaption(String sourcePath) async {
  return suggestCollageCaption([sourcePath]);
}
