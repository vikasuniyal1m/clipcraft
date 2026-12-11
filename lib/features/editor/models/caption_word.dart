// Per-word caption timing for karaoke highlight.

/// A single word with its own timing, when the engine reports word timestamps.
///
/// Groq Whisper returns these when `timestamp_granularities[]` includes
/// `word`. Timings are copied onto [TextLayer.words] for karaoke highlight.
class CaptionWord {
  /// Creates a [CaptionWord].
  const CaptionWord({
    required this.startMs,
    required this.endMs,
    required this.text,
  });

  /// Parses a word from saved project JSON.
  factory CaptionWord.fromJson(Map<String, dynamic> json) {
    return CaptionWord(
      startMs: json['startMs'] as int? ?? 0,
      endMs: json['endMs'] as int? ?? 0,
      text: json['text'] as String? ?? '',
    );
  }

  /// Word start, in the same time base as the parent caption.
  final int startMs;

  /// Word end, in the same time base as the parent caption.
  final int endMs;

  /// The word itself.
  final String text;

  /// Returns a copy shifted by [deltaMs] and scaled by [scale].
  CaptionWord shifted({required int deltaMs, double scale = 1.0}) {
    return CaptionWord(
      startMs: deltaMs + (startMs * scale).round(),
      endMs: deltaMs + (endMs * scale).round(),
      text: text,
    );
  }

  /// Serializes for project JSON.
  Map<String, dynamic> toJson() => {
        'startMs': startMs,
        'endMs': endMs,
        'text': text,
      };
}

/// Index of the spoken word at [positionMs], or `null` before the first word.
///
/// After a word ends, the last spoken word stays highlighted until the next
/// one starts (CapCut-style karaoke hold).
int? karaokeActiveWordIndex(List<CaptionWord> words, int positionMs) {
  if (words.isEmpty) return null;
  for (var i = 0; i < words.length; i++) {
    final word = words[i];
    if (positionMs >= word.startMs && positionMs < word.endMs) return i;
  }
  for (var i = words.length - 1; i >= 0; i--) {
    if (positionMs >= words[i].startMs) return i;
  }
  return null;
}

/// Accent used for the active karaoke word (bright yellow).
const String kKaraokeHighlightHex = '#FFFFEB3B';
