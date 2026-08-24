import 'package:flutter_starter_kit/features/editor/utils/timeline_layout.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('timelineWidthForMs', () {
    test('maps duration linearly so clip widths sum to the track', () {
      const a = 1234;
      const b = 4321;
      expect(
        timelineWidthForMs(a) + timelineWidthForMs(b),
        closeTo(timelineWidthForMs(a + b), 0.0001),
      );
    });

    test('does not inflate short clips past their duration', () {
      expect(timelineWidthForMs(100), closeTo(5.6, 0.0001));
      expect(timelineWidthForMs(0), 0);
    });
  });

  group('clipSourceAtTimelineMs', () {
    test('maps the playhead into the clip under the needle', () {
      const clips = [
        VideoClip(
          id: 'a',
          sourcePath: '/a.mp4',
          sourceDurationMs: 4000,
          trimEndMs: 4000,
        ),
        VideoClip(
          id: 'b',
          sourcePath: '/b.mp4',
          sourceDurationMs: 5000,
          trimStartMs: 500,
          trimEndMs: 3500,
          timelineStartMs: 4000,
        ),
      ];
      expect(clipSourceAtTimelineMs(clips, 0).clipIndex, 0);
      expect(clipSourceAtTimelineMs(clips, 0).sourceMs, 0);
      expect(clipSourceAtTimelineMs(clips, 2500).sourceMs, 2500);
      expect(clipSourceAtTimelineMs(clips, 4000).clipIndex, 1);
      expect(clipSourceAtTimelineMs(clips, 4000).sourceMs, 500);
      expect(clipSourceAtTimelineMs(clips, 5000).sourceMs, 1500);
    });
  });

  group('clampScrubSourceMs', () {
    test('keeps a queued scrub when trim is not bound yet', () {
      expect(
        clampScrubSourceMs(
          sourceMs: 2500,
          trimStartMs: 0,
          trimEndMs: 0,
          durationMs: 8000,
        ),
        2500,
      );
    });

    test('clamps into the trim window', () {
      expect(
        clampScrubSourceMs(
          sourceMs: 50,
          trimStartMs: 1000,
          trimEndMs: 5000,
        ),
        1000,
      );
      expect(
        clampScrubSourceMs(
          sourceMs: 9000,
          trimStartMs: 1000,
          trimEndMs: 5000,
        ),
        4999,
      );
    });
  });
}
