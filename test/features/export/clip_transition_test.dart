import 'package:flutter_starter_kit/features/projects/models/clip_transition.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('clip transitions', () {
    test('maps dissolve and fades to xfade names', () {
      expect(xfadeNameForType(ClipTransitionType.dissolve), 'fade');
      expect(xfadeNameForType(ClipTransitionType.fadeToBlack), 'fadeblack');
      expect(xfadeNameForType(ClipTransitionType.fadeToWhite), 'fadewhite');
      expect(xfadeNameForType(null), isNull);
      expect(xfadeNameForType(ClipTransitionType.none), isNull);
    });

    test('maps expanded InShot-style transitions to xfade', () {
      expect(xfadeNameForType(ClipTransitionType.slideRight), 'slideright');
      expect(xfadeNameForType(ClipTransitionType.circleOpen), 'circleopen');
      expect(xfadeNameForType(ClipTransitionType.zoomIn), 'zoomin');
      expect(xfadeNameForType(ClipTransitionType.hblur), 'hblur');
      expect(xfadeNameForType(ClipTransitionType.squeezeV), 'squeezev');
      expect(ClipTransitionType.needsFfmpeg(ClipTransitionType.hblur), isTrue);
      expect(ClipTransitionType.needsFfmpeg(ClipTransitionType.dissolve), isFalse);
      expect(
        clipTransitionCatalog.length,
        greaterThan(ClipTransitionType.pveNative.length),
      );
    });

    test('clamps duration to the shorter clip', () {
      expect(
        clampTransitionDurationMs(
          requestedMs: 800,
          outgoingVisibleMs: 5000,
          incomingVisibleMs: 5000,
        ),
        800,
      );
      expect(
        clampTransitionDurationMs(
          requestedMs: 2000,
          outgoingVisibleMs: 400,
          incomingVisibleMs: 5000,
        ),
        320,
      );
      expect(
        clampTransitionDurationMs(
          requestedMs: 500,
          outgoingVisibleMs: 50,
          incomingVisibleMs: 50,
        ),
        0,
      );
    });

    test('builds xfade filter_complex with offset', () {
      expect(
        buildXfadeFilterComplex(
          xfadeName: 'fade',
          durationSec: 0.5,
          offsetSec: 4.5,
        ),
        '[0:v][1:v]xfade=transition=fade:duration=0.500:offset=4.500[v];'
        '[0:a][1:a]acrossfade=d=0.500[a]',
      );
    });

    test('VideoClip round-trips transition JSON', () {
      const clip = VideoClip(
        id: 'c1',
        sourcePath: '/a.mp4',
        sourceDurationMs: 4000,
        transitionType: ClipTransitionType.dissolve,
        transitionDurationMs: 700,
      );
      final parsed = VideoClip.fromJson(clip.toJson());
      expect(parsed.transitionType, ClipTransitionType.dissolve);
      expect(parsed.transitionDurationMs, 700);
      expect(parsed.hasExportTransition, isTrue);
      expect(clip.copyWith(clearTransition: true).transitionType, isNull);
    });
  });
}
