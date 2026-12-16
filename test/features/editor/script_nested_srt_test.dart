import 'package:flutter_starter_kit/features/editor/models/caption_word.dart';
import 'package:flutter_starter_kit/features/editor/utils/nested_sequence.dart';
import 'package:flutter_starter_kit/features/editor/utils/script_to_timeline.dart';
import 'package:flutter_starter_kit/features/export/utils/srt_exporter.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/text_layer.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('script + nested + srt words', () {
    test('script beats pace across timeline', () {
      final beats = scriptBeatsFromText(
        script: 'Hook one. Hook two. Close.',
        timelineDurationMs: 9000,
      );
      expect(beats.length, 3);
      expect(beats.first.startMs, 0);
      expect(textLayersFromScriptBeats(beats), hasLength(3));
    });

    test('nested expand offsets child clips', () {
      final host = const VideoClip(
        id: 'host',
        sourcePath: '/h.mp4',
        sourceDurationMs: 1000,
        timelineStartMs: 5000,
        nestedProjectId: 'child',
      );
      final nested = EditorProject.create(
        id: 'child',
        name: 'n',
        canvasPreset: CanvasPreset.portrait916,
      ).copyWith(
        videoClips: const [
          VideoClip(
            id: 'c1',
            sourcePath: '/c.mp4',
            sourceDurationMs: 2000,
            timelineStartMs: 100,
          ),
        ],
      );
      final flat = expandNestedSequence(host: host, nested: nested);
      expect(flat, hasLength(1));
      expect(flat.first.timelineStartMs, 5100);
      expect(flat.first.isNestedSequence, isFalse);
    });

    test('srt emits per-word cues when words exist', () {
      const layer = TextLayer(
        id: 't1',
        text: 'hello world',
        timelineStartMs: 1000,
        durationMs: 2000,
        isCaption: true,
        words: [
          CaptionWord(startMs: 0, endMs: 400, text: 'hello'),
          CaptionWord(startMs: 400, endMs: 900, text: 'world'),
        ],
      );
      final srt = buildSrtFromCaptionLayers([layer]);
      expect(srt, contains('hello'));
      expect(srt, contains('world'));
      expect(srt, contains(formatSrtTimestamp(1000)));
      expect(srt, contains(formatSrtTimestamp(1400)));
    });
  });
}
