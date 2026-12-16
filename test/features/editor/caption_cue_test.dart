import 'package:flutter_starter_kit/features/editor/models/caption_cue.dart';
import 'package:flutter_starter_kit/features/export/data/ffmpeg_export_repository.dart';
import 'package:flutter_starter_kit/features/projects/models/text_layer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('normalizeCaptionCues', () {
    test('drops empty text and clamps cues inside the video', () {
      final cues = normalizeCaptionCues(
        const [
          CaptionCue(startMs: 0, endMs: 1000, text: '  '),
          CaptionCue(startMs: 500, endMs: 9000, text: 'hello'),
        ],
        videoDurationMs: 4000,
      );

      expect(cues, hasLength(1));
      expect(cues.single.text, 'hello');
      expect(cues.single.endMs, 4000);
    });

    test('never leaves overlapping cues on screen at once', () {
      final cues = normalizeCaptionCues(
        const [
          CaptionCue(startMs: 0, endMs: 3000, text: 'first'),
          CaptionCue(startMs: 2000, endMs: 4000, text: 'second'),
        ],
        videoDurationMs: 10000,
      );

      expect(cues, hasLength(2));
      expect(cues.first.endMs, lessThanOrEqualTo(cues.last.startMs));
    });

    test('merges a too-short cue into its neighbour', () {
      final cues = normalizeCaptionCues(
        const [
          CaptionCue(startMs: 0, endMs: 200, text: 'uh'),
          CaptionCue(startMs: 300, endMs: 2000, text: 'huh'),
        ],
        videoDurationMs: 10000,
      );

      expect(cues, hasLength(1));
      expect(cues.single.text, 'uh huh');
      expect(cues.single.endMs, 2000);
    });

    test('keeps word timings that survive a merge', () {
      final cues = normalizeCaptionCues(
        const [
          CaptionCue(
            startMs: 0,
            endMs: 200,
            text: 'uh',
            words: [CaptionWord(startMs: 0, endMs: 200, text: 'uh')],
          ),
          CaptionCue(
            startMs: 300,
            endMs: 2000,
            text: 'huh',
            words: [CaptionWord(startMs: 300, endMs: 2000, text: 'huh')],
          ),
        ],
        videoDurationMs: 10000,
      );

      expect(cues.single.words.map((w) => w.text), ['uh', 'huh']);
    });

    test('discards word timings clamped outside the cue', () {
      final cues = normalizeCaptionCues(
        const [
          CaptionCue(
            startMs: 0,
            endMs: 9000,
            text: 'hello world',
            words: [
              CaptionWord(startMs: 0, endMs: 500, text: 'hello'),
              CaptionWord(startMs: 5000, endMs: 6000, text: 'world'),
            ],
          ),
        ],
        videoDurationMs: 2000,
      );

      expect(cues.single.words.map((w) => w.text), ['hello']);
    });
  });

  group('captionCueToTextLayer', () {
    test('places the caption at the cue position and tags it', () {
      const cue = CaptionCue(startMs: 1500, endMs: 3200, text: 'hi there');
      final layer = captionCueToTextLayer(cue);

      expect(layer.timelineStartMs, 1500);
      expect(layer.durationMs, 1700);
      expect(layer.trimEndMs, 1700);
      expect(layer.isCaption, isTrue);
      expect(layer.text, 'hi there');
    });

    test('copies word timings onto the text layer for karaoke', () {
      const cue = CaptionCue(
        startMs: 1000,
        endMs: 3000,
        text: 'hello world',
        words: [
          CaptionWord(startMs: 1000, endMs: 1600, text: 'hello'),
          CaptionWord(startMs: 1700, endMs: 2500, text: 'world'),
        ],
      );
      final layer = captionCueToTextLayer(cue);

      expect(layer.hasKaraokeWords, isTrue);
      expect(layer.words, hasLength(2));
      expect(layer.words.first.text, 'hello');
      expect(layer.words.last.endMs, 2500);
    });

    test('every style stays tagged and keeps the cue timing', () {
      const cue = CaptionCue(startMs: 0, endMs: 1000, text: 'x');
      for (final style in CaptionStyle.values) {
        final layer = captionCueToTextLayer(cue, style: style);
        expect(layer.isCaption, isTrue, reason: '$style');
        expect(layer.durationMs, 1000, reason: '$style');
      }
    });

    test('styles differ from one another', () {
      const cue = CaptionCue(startMs: 0, endMs: 1000, text: 'x');
      final sizes = {
        for (final style in CaptionStyle.values)
          captionCueToTextLayer(cue, style: style).fontSize,
      };
      expect(sizes.length, greaterThan(1));
    });

    test('survives a JSON round trip as a caption', () {
      const cue = CaptionCue(
        startMs: 200,
        endMs: 900,
        text: 'round trip',
        words: [
          CaptionWord(startMs: 200, endMs: 500, text: 'round'),
          CaptionWord(startMs: 520, endMs: 900, text: 'trip'),
        ],
      );
      final layer = captionCueToTextLayer(cue, style: CaptionStyle.bold);
      final restored = TextLayer.fromJson(layer.toJson());

      expect(restored.isCaption, isTrue);
      expect(restored.text, 'round trip');
      expect(restored.timelineStartMs, 200);
      expect(restored.words, hasLength(2));
      expect(restored.words.first.text, 'round');
      expect(restored.hasKaraokeWords, isTrue);
    });
  });

  group('karaokeActiveWordIndex', () {
    const words = [
      CaptionWord(startMs: 0, endMs: 400, text: 'one'),
      CaptionWord(startMs: 500, endMs: 900, text: 'two'),
    ];

    test('returns null before the first word', () {
      expect(karaokeActiveWordIndex(words, -10), isNull);
    });

    test('highlights the spoken word and holds until the next', () {
      expect(karaokeActiveWordIndex(words, 100), 0);
      expect(karaokeActiveWordIndex(words, 450), 0);
      expect(karaokeActiveWordIndex(words, 500), 1);
      expect(karaokeActiveWordIndex(words, 1200), 1);
    });
  });

  group('caption readability & FFmpeg color parity', () {
    test('every CaptionStyle guarantees contrast backing or stroke+shadow', () {
      const cue = CaptionCue(startMs: 0, endMs: 1200, text: 'hello');
      for (final style in CaptionStyle.values) {
        final layer = captionCueToTextLayer(cue, style: style);
        final hasBacking = !layer.backgroundColor.startsWith('#00');
        final hasStroke = layer.strokeWidth >= 2;
        expect(layer.bold, isTrue, reason: '$style should use bold weight');
        expect(
          hasBacking || (hasStroke && layer.shadowEnabled),
          isTrue,
          reason: '$style needs backing pill or stroke+shadow for bright frames',
        );
      }
    });

    test('formatFfmpegColor converts ARGB hex to 0xRRGGBB@alpha', () {
      expect(
        FfmpegExportRepository.formatFfmpegColor('#FFFFFFFF'),
        '0xFFFFFF',
      );
      expect(
        FfmpegExportRepository.formatFfmpegColor('#FFFFE23F'),
        '0xFFE23F',
      );
      expect(
        FfmpegExportRepository.formatFfmpegColor('#CC000000'),
        '0x000000@0.80',
      );
      expect(
        FfmpegExportRepository.formatFfmpegColor('#00000000'),
        isNull,
      );
      expect(
        FfmpegExportRepository.formatFfmpegColor(
          '#FF000000',
          opacityMultiplier: 0.5,
        ),
        '0x000000@0.50',
      );
    });
  });
}
