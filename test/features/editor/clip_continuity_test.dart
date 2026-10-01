import 'package:flutter_starter_kit/features/editor/utils/clip_continuity.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

VideoClip clip({
  required String id,
  String source = '/tmp/a.mp4',
  required int trimStartMs,
  required int trimEndMs,
  double speed = 1.0,
  String speedCurve = 'none',
  bool reversed = false,
  String? transitionType,
}) {
  return VideoClip(
    id: id,
    sourcePath: source,
    sourceDurationMs: 60000,
    trimStartMs: trimStartMs,
    trimEndMs: trimEndMs,
    speed: speed,
    speedCurve: speedCurve,
    reversed: reversed,
    transitionType: transitionType,
  );
}

void main() {
  group('clipsAreContinuous', () {
    test('two halves of a split play through as one decode', () {
      expect(
        clipsAreContinuous(
          current: clip(id: 'a', trimStartMs: 0, trimEndMs: 500),
          next: clip(id: 'b', trimStartMs: 500, trimEndMs: 1000),
        ),
        isTrue,
      );
    });

    test('a chain of beat cuts is continuous at every boundary', () {
      final pieces = [
        for (var i = 0; i < 12; i++)
          clip(id: 'p$i', trimStartMs: i * 420, trimEndMs: (i + 1) * 420),
      ];
      for (var i = 0; i < pieces.length - 1; i++) {
        expect(
          clipsAreContinuous(current: pieces[i], next: pieces[i + 1]),
          isTrue,
          reason: 'boundary $i should not need a new decoder',
        );
      }
    });

    test('tolerates a rounding-sized gap but not a real one', () {
      expect(
        clipsAreContinuous(
          current: clip(id: 'a', trimStartMs: 0, trimEndMs: 500),
          next: clip(id: 'b', trimStartMs: 540, trimEndMs: 1000),
        ),
        isTrue,
      );
      expect(
        clipsAreContinuous(
          current: clip(id: 'a', trimStartMs: 0, trimEndMs: 500),
          next: clip(id: 'b', trimStartMs: 3000, trimEndMs: 4000),
        ),
        isFalse,
      );
    });

    test('is false without a next clip', () {
      expect(
        clipsAreContinuous(
          current: clip(id: 'a', trimStartMs: 0, trimEndMs: 500),
        ),
        isFalse,
      );
    });

    test('is false across different media files', () {
      expect(
        clipsAreContinuous(
          current: clip(id: 'a', trimStartMs: 0, trimEndMs: 500),
          next: clip(
            id: 'b',
            source: '/tmp/b.mp4',
            trimStartMs: 500,
            trimEndMs: 1000,
          ),
        ),
        isFalse,
      );
    });

    test('is false when either piece is reversed', () {
      expect(
        clipsAreContinuous(
          current: clip(id: 'a', trimStartMs: 0, trimEndMs: 500, reversed: true),
          next: clip(id: 'b', trimStartMs: 500, trimEndMs: 1000),
        ),
        isFalse,
      );
      expect(
        clipsAreContinuous(
          current: clip(id: 'a', trimStartMs: 0, trimEndMs: 500),
          next: clip(
            id: 'b',
            trimStartMs: 500,
            trimEndMs: 1000,
            reversed: true,
          ),
        ),
        isFalse,
      );
    });

    test('is false when the pieces need different playback rates', () {
      expect(
        clipsAreContinuous(
          current: clip(id: 'a', trimStartMs: 0, trimEndMs: 500),
          next: clip(id: 'b', trimStartMs: 500, trimEndMs: 1000, speed: 2),
        ),
        isFalse,
      );
      expect(
        clipsAreContinuous(
          current: clip(id: 'a', trimStartMs: 0, trimEndMs: 500),
          next: clip(
            id: 'b',
            trimStartMs: 500,
            trimEndMs: 1000,
            speedCurve: 'montage',
          ),
        ),
        isFalse,
      );
    });

    test('is false when the cut carries an export transition', () {
      expect(
        clipsAreContinuous(
          current: clip(
            id: 'a',
            trimStartMs: 0,
            trimEndMs: 500,
            transitionType: 'dissolve',
          ),
          next: clip(id: 'b', trimStartMs: 500, trimEndMs: 1000),
        ),
        isFalse,
      );
    });

    test('is false for a clip compared against itself', () {
      final only = clip(id: 'a', trimStartMs: 0, trimEndMs: 500);
      expect(clipsAreContinuous(current: only, next: only), isFalse);
    });
  });
}
