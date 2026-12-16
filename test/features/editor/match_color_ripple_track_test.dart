import 'package:flutter_starter_kit/features/editor/utils/layer_motion_track.dart';
import 'package:flutter_starter_kit/features/editor/utils/match_color.dart';
import 'package:flutter_starter_kit/features/editor/utils/ripple_overlays.dart';
import 'package:flutter_starter_kit/features/editor/utils/timeline_layout.dart';
import 'package:flutter_starter_kit/features/projects/models/audio_track.dart';
import 'package:flutter_starter_kit/features/projects/models/clip_filter_state.dart';
import 'package:flutter_starter_kit/features/projects/models/clip_keyframe.dart';
import 'package:flutter_starter_kit/features/projects/models/motion_track_point.dart';
import 'package:flutter_starter_kit/features/projects/models/sticker_layer.dart';
import 'package:flutter_starter_kit/features/projects/models/text_layer.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Match Color', () {
    test('copies source grade onto target clip', () {
      const source = VideoClip(
        id: 'a',
        sourcePath: '/a.mp4',
        sourceDurationMs: 3000,
        filter: ClipFilterState(temperature: 0.4, saturation: 0.2),
      );
      const target = VideoClip(
        id: 'b',
        sourcePath: '/b.mp4',
        sourceDurationMs: 3000,
        filter: ClipFilterState(brightness: 0.5),
      );
      final matched = matchClipColor(
        clips: const [source, target],
        targetClipId: 'b',
        sourceClipId: 'a',
      );
      expect(matched, isNotNull);
      expect(matched!.filter.temperature, 0.4);
      expect(matched.filter.saturation, 0.2);
      expect(matched.filter.brightness, 0);
    });
  });

  group('Ripple overlays', () {
    test('shifts text/audio after shortened main clip', () {
      const before = VideoClip(
        id: 'c1',
        sourcePath: '/a.mp4',
        sourceDurationMs: 5000,
        trimEndMs: 5000,
        timelineStartMs: 0,
      );
      final shortened = before.copyWith(trimEndMs: 3000);
      final packed = recalculateTimelinePositions([shortened]);
      const text = TextLayer(
        id: 't1',
        text: 'Hi',
        timelineStartMs: 4500,
      );
      const audio = AudioTrack(
        id: 'a1',
        sourcePath: '/m.m4a',
        sourceDurationMs: 2000,
        timelineStartMs: 4800,
      );
      final result = rippleOverlaysForClipEdit(
        oldClip: before,
        newClips: packed,
        textLayers: const [text],
        stickerLayers: const [],
        audioTracks: const [audio],
      );
      expect(result.deltaMs, -2000);
      expect(result.textLayers.first.timelineStartMs, 2500);
      expect(result.audioTracks.first.timelineStartMs, 2800);
    });
  });

  group('Motion track', () {
    test('JSON round-trips trackClipId', () {
      const layer = TextLayer(
        id: 't1',
        text: 'Go',
        timelineStartMs: 0,
        trackClipId: 'c1',
      );
      expect(TextLayer.fromJson(layer.toJson()).trackClipId, 'c1');
      const sticker = StickerLayer(
        id: 's1',
        stickerId: 'star',
        timelineStartMs: 0,
        trackClipId: 'c1',
      );
      expect(StickerLayer.fromJson(sticker.toJson()).trackClipId, 'c1');
    });

    test('follows clip keyframe motion', () {
      const clip = VideoClip(
        id: 'c1',
        sourcePath: '/a.mp4',
        sourceDurationMs: 4000,
        trimEndMs: 4000,
        timelineStartMs: 0,
        keyframes: [
          ClipTransformKeyframe(timeMs: 0, x: 0, y: 0),
          ClipTransformKeyframe(timeMs: 2000, x: 0.4, y: -0.2),
        ],
      );
      final mid = resolveTrackedLayerTransform(
        baseX: 0.1,
        baseY: 0.1,
        baseScale: 1,
        baseRotationDeg: 0,
        trackClipId: 'c1',
        clips: const [clip],
        timelineMs: 2000,
      );
      expect(mid.x, closeTo(0.5, 0.01));
      expect(mid.y, closeTo(-0.1, 0.01));
    });

    test('pose path offsets from first sample', () {
      const points = [
        MotionTrackPoint(timeMs: 0, x: 0.0, y: 0.0),
        MotionTrackPoint(timeMs: 1000, x: 0.4, y: -0.2),
      ];
      final mid = resolveTrackedLayerTransform(
        baseX: 0.1,
        baseY: 0.05,
        baseScale: 1,
        baseRotationDeg: 0,
        trackClipId: null,
        clips: const [],
        timelineMs: 1000,
        motionTrackPoints: points,
      );
      expect(mid.x, closeTo(0.5, 0.01));
      expect(mid.y, closeTo(-0.15, 0.01));
      final roundTrip = TextLayer(
        id: 't',
        text: 'x',
        timelineStartMs: 0,
        motionTrackTarget: MotionTrackTargets.hand,
        motionTrackPoints: points,
      );
      final again = TextLayer.fromJson(roundTrip.toJson());
      expect(again.motionTrackTarget, MotionTrackTargets.hand);
      expect(again.motionTrackPoints.length, 2);
      expect(again.isMotionTracked, isTrue);
    });
  });
}
