// One transcribed caption segment on the project timeline.

import '../../projects/models/text_layer.dart';
import 'caption_word.dart';

export 'caption_word.dart';

/// Shortest cue we keep on screen so captions stay readable.
const int kMinCaptionDurationMs = 700;

/// Cues closer than this are merged into one caption.
const int kCaptionMergeGapMs = 180;

/// Overlap small enough to be a rounding artifact rather than real overlap.
///
/// Anything deeper than this is treated as two genuinely different cues (for
/// example clip audio and a voiceover talking at once) and is split apart
/// instead of being concatenated into one unreadable caption.
const int kCaptionOverlapToleranceMs = 120;

/// A timed speech segment produced by the transcription engine.
class CaptionCue {
  /// Creates a [CaptionCue] spanning [startMs] … [endMs] on the timeline.
  const CaptionCue({
    required this.startMs,
    required this.endMs,
    required this.text,
    this.words = const [],
  });

  /// Timeline position where the caption appears (ms).
  final int startMs;

  /// Timeline position where the caption disappears (ms).
  final int endMs;

  /// Spoken words for this segment.
  final String text;

  /// Per-word timings, or empty when the engine reported none.
  final List<CaptionWord> words;

  /// Visible length in milliseconds (never negative).
  int get durationMs {
    final span = endMs - startMs;
    return span < 0 ? 0 : span;
  }

  CaptionCue copyWith({
    int? startMs,
    int? endMs,
    String? text,
    List<CaptionWord>? words,
  }) {
    return CaptionCue(
      startMs: startMs ?? this.startMs,
      endMs: endMs ?? this.endMs,
      text: text ?? this.text,
      words: words ?? this.words,
    );
  }
}

/// Cleans raw engine output: trims text, drops empties, merges tiny gaps and
/// clamps every cue inside `0 … [videoDurationMs]`.
List<CaptionCue> normalizeCaptionCues(
  List<CaptionCue> cues, {
  required int videoDurationMs,
}) {
  if (cues.isEmpty || videoDurationMs <= 0) return const [];

  final cleaned = <CaptionCue>[];
  for (final cue in cues) {
    final text = cue.text.trim();
    if (text.isEmpty) continue;
    final start = cue.startMs.clamp(0, videoDurationMs).toInt();
    var end = cue.endMs.clamp(0, videoDurationMs).toInt();
    if (end <= start) end = start + kMinCaptionDurationMs;
    if (end > videoDurationMs) end = videoDurationMs;
    if (end <= start) continue;
    cleaned.add(
      CaptionCue(
        startMs: start,
        endMs: end,
        text: text,
        // Drop word timings that fell outside the clamped cue.
        words: cue.words
            .where((word) => word.endMs > start && word.startMs < end)
            .toList(),
      ),
    );
  }
  if (cleaned.isEmpty) return const [];

  cleaned.sort((a, b) => a.startMs.compareTo(b.startMs));

  final merged = <CaptionCue>[cleaned.first];
  for (final cue in cleaned.skip(1)) {
    final last = merged.last;
    final gap = cue.startMs - last.endMs;
    final lastTooShort = last.durationMs < kMinCaptionDurationMs;
    final tinyOverlap = gap < 0 && gap >= -kCaptionOverlapToleranceMs;
    if (gap <= kCaptionMergeGapMs && (lastTooShort || tinyOverlap)) {
      merged[merged.length - 1] = last.copyWith(
        endMs: cue.endMs > last.endMs ? cue.endMs : last.endMs,
        text: '${last.text} ${cue.text}',
        words: [...last.words, ...cue.words],
      );
      continue;
    }
    // Never let cues overlap — the earlier one ends where the next begins.
    if (cue.startMs < last.endMs) {
      merged[merged.length - 1] = last.copyWith(
        endMs: cue.startMs,
        words: last.words
            .where((word) => word.startMs < cue.startMs)
            .toList(),
      );
    }
    merged.add(cue);
  }

  return merged.where((cue) => cue.durationMs > 0).toList();
}

/// Look applied to every caption produced by one Auto Caption run.
enum CaptionStyle {
  /// White text on a translucent bar — the safest, most readable default.
  classic,

  /// Large bold white text with a heavy outline, no background bar.
  bold,

  /// Yellow subtitle text with a thin dark outline (broadcast style).
  highlight,

  /// Small, unobtrusive white text with only a soft shadow.
  minimal,

  /// Viral meme look — thick white fill, heavy black stroke.
  meme,

  /// Neon cyan fill with dark stroke (Reels style).
  neon,

  /// Soft pink fill for lifestyle / aesthetic packs.
  soft,

  /// Upper boxed bar, large bold white (news / podcast).
  boxed,
}

/// Short label for [style], used by the AI panel chips.
String captionStyleLabel(CaptionStyle style) {
  return switch (style) {
    CaptionStyle.classic => 'Classic',
    CaptionStyle.bold => 'Bold',
    CaptionStyle.highlight => 'Highlight',
    CaptionStyle.minimal => 'Minimal',
    CaptionStyle.meme => 'Meme',
    CaptionStyle.neon => 'Neon',
    CaptionStyle.soft => 'Soft',
    CaptionStyle.boxed => 'Boxed',
  };
}

/// Builds a subtitle-styled [TextLayer] for [cue] near the bottom of the frame.
///
/// The layer is tagged with `isCaption` so a later run can replace it without
/// disturbing hand-written text.
TextLayer captionCueToTextLayer(
  CaptionCue cue, {
  CaptionStyle style = CaptionStyle.classic,
}) {
  final base = TextLayer(
    id: TextLayer.newId(),
    text: cue.text,
    timelineStartMs: cue.startMs,
    durationMs: cue.durationMs,
    trimEndMs: cue.durationMs,
    x: 0,
    y: 0.72,
    fontFamily: 'Open Sans',
    alignment: 'center',
    isCaption: true,
    words: cue.words,
    inAnimation: 'fade',
    inAnimationDurationMs: 180,
    outAnimation: 'fade',
    outAnimationDurationMs: 180,
  );

  return switch (style) {
    CaptionStyle.classic => base.copyWith(
        fontSize: 22,
        bold: true,
        color: '#FFFFFFFF',
        backgroundColor: '#CC000000',
        strokeColor: '#B3000000',
        strokeWidth: 1,
        shadowEnabled: true,
        shadowColor: '#CC000000',
        shadowOpacity: 0.75,
        shadowBlur: 6,
      ),
    CaptionStyle.bold => base.copyWith(
        fontSize: 28,
        bold: true,
        color: '#FFFFFFFF',
        backgroundColor: '#00000000',
        strokeColor: '#FF000000',
        strokeWidth: 4,
        shadowEnabled: true,
        shadowColor: '#CC000000',
        shadowOpacity: 0.8,
        shadowBlur: 10,
      ),
    CaptionStyle.highlight => base.copyWith(
        fontSize: 26,
        bold: true,
        color: '#FFFFE23F',
        backgroundColor: '#73000000',
        strokeColor: '#FF111111',
        strokeWidth: 3,
        shadowEnabled: true,
        shadowColor: '#CC000000',
        shadowOpacity: 0.75,
        shadowBlur: 8,
      ),
    CaptionStyle.minimal => base.copyWith(
        fontSize: 20,
        bold: true,
        color: '#FFFFFFFF',
        backgroundColor: '#00000000',
        strokeColor: '#CC000000',
        strokeWidth: 2,
        shadowEnabled: true,
        shadowColor: '#CC000000',
        shadowOpacity: 0.85,
        shadowBlur: 6,
      ),
    CaptionStyle.meme => base.copyWith(
        fontSize: 32,
        bold: true,
        color: '#FFFFFFFF',
        backgroundColor: '#00000000',
        strokeColor: '#FF000000',
        strokeWidth: 6,
        shadowEnabled: true,
        shadowColor: '#CC000000',
        shadowOpacity: 0.85,
        shadowBlur: 2,
      ),
    CaptionStyle.neon => base.copyWith(
        fontSize: 26,
        bold: true,
        color: '#FF22F2FF',
        backgroundColor: '#800B1026',
        strokeColor: '#FF0B1026',
        strokeWidth: 4,
        shadowEnabled: true,
        shadowColor: '#FF0B1026',
        shadowOpacity: 0.75,
        shadowBlur: 10,
      ),
    CaptionStyle.soft => base.copyWith(
        fontSize: 23,
        bold: true,
        color: '#FFFFEBF4',
        backgroundColor: '#A61A1020',
        strokeColor: '#991A1020',
        strokeWidth: 1,
        shadowEnabled: true,
        shadowColor: '#B3000000',
        shadowOpacity: 0.7,
        shadowBlur: 8,
      ),
    CaptionStyle.boxed => base.copyWith(
        fontSize: 26,
        bold: true,
        color: '#FFFFFFFF',
        backgroundColor: '#E6000000',
        shadowEnabled: true,
        shadowColor: '#80000000',
        shadowOpacity: 0.5,
        shadowBlur: 4,
      ),
  };
}
