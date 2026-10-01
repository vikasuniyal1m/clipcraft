import 'package:flutter_starter_kit/features/editor/utils/timeline_layout.dart';
import 'package:flutter_starter_kit/features/projects/models/audio_track.dart';
import 'package:flutter_starter_kit/features/projects/models/sticker_layer.dart';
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

  group('timelineTracksHeight', () {
    test('gives the lanes what they want when the dock is roomy', () {
      expect(
        timelineTracksHeight(laneHeight: 120, maxHeight: 300),
        120,
      );
    });

    test('never exceeds the space left by the time label', () {
      // The 50.4 px dock a tall tool panel leaves behind.
      final height = timelineTracksHeight(laneHeight: 120, maxHeight: 50.4);
      expect(height + kTimeLabelBarHeight, lessThanOrEqualTo(50.4));
    });

    test('shrinks the lanes rather than overflowing a short dock', () {
      expect(
        timelineTracksHeight(laneHeight: 120, maxHeight: 50.4),
        closeTo(32.4, 0.0001),
      );
    });

    test('never returns a negative height', () {
      expect(timelineTracksHeight(laneHeight: 120, maxHeight: 10), 0);
      expect(timelineTracksHeight(laneHeight: 120, maxHeight: 0), 0);
    });

    test('uses the full lane height when the dock is unconstrained', () {
      expect(
        timelineTracksHeight(laneHeight: 120, maxHeight: double.infinity),
        120,
      );
    });

    // Below the label bar height nothing can fit, so sweep realistic docks.
    test('total never exceeds any dock tall enough for the label', () {
      for (var maxH = 20.0; maxH <= 400; maxH += 7.3) {
        final height = timelineTracksHeight(laneHeight: 120, maxHeight: maxH);
        expect(height + kTimeLabelBarHeight, lessThanOrEqualTo(maxH + 0.0001));
      }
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

    test('maps timeline through clip speed', () {
      const clips = [
        VideoClip(
          id: 'a',
          sourcePath: '/a.mp4',
          sourceDurationMs: 4000,
          trimEndMs: 4000,
          speed: 2.0,
        ),
      ];
      expect(clips.first.visibleDurationMs, 2000);
      expect(clipSourceAtTimelineMs(clips, 1000).sourceMs, 2000);
      expect(
        videoSourceToTimelineMs(clip: clips.first, sourceMs: 2000),
        1000,
      );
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

  group('clampAudioTimelineStartMs', () {
    test('rejects a negative start', () {
      expect(clampAudioTimelineStartMs(-400), 0);
    });

    test('keeps a positive start even past video length', () {
      expect(clampAudioTimelineStartMs(0), 0);
      expect(clampAudioTimelineStartMs(2500), 2500);
      expect(clampAudioTimelineStartMs(12000), 12000);
    });
  });

  group('timelineMsForPixelDelta', () {
    test('maps one second of pixels to 1000ms', () {
      expect(timelineMsForPixelDelta(kTimelinePixelsPerSecond), 1000);
      expect(timelineMsForPixelDelta(-kTimelinePixelsPerSecond), -1000);
    });
  });

  group('videoSourceToTimelineMs', () {
    test('converts a trimmed later clip to global timeline time', () {
      const clip = VideoClip(
        id: 'b',
        sourcePath: '/b.mp4',
        sourceDurationMs: 5000,
        trimStartMs: 500,
        trimEndMs: 3500,
        timelineStartMs: 4000,
      );
      expect(
        videoSourceToTimelineMs(clip: clip, sourceMs: 500),
        4000,
      );
      expect(
        videoSourceToTimelineMs(clip: clip, sourceMs: 1500),
        5000,
      );
    });
  });

  group('audioTimelineGeometry', () {
    test('places the clip from start with full visible duration', () {
      final geometry = audioTimelineGeometry(
        timelineStartMs: 2000,
        visibleDurationMs: 3000,
      );
      expect(geometry.startMs, 2000);
      expect(geometry.endMs, 5000);
      expect(geometry.leftPx, closeTo(timelineWidthForMs(2000), 0.0001));
      expect(geometry.widthPx, closeTo(timelineWidthForMs(3000), 0.0001));
    });

    test('can extend past the video duration', () {
      final geometry = audioTimelineGeometry(
        timelineStartMs: 8000,
        visibleDurationMs: 4000,
      );
      expect(geometry.endMs, 12000);
      expect(geometry.widthPx, closeTo(timelineWidthForMs(4000), 0.0001));
    });

    test('clamps a negative start before converting to pixels', () {
      final geometry = audioTimelineGeometry(
        timelineStartMs: -1500,
        visibleDurationMs: 2000,
      );
      expect(geometry.startMs, 0);
      expect(geometry.leftPx, 0);
      expect(geometry.endMs, 2000);
    });
  });

  group('nextAudioTimelineStartMs', () {
    test('starts at zero when the lane is empty', () {
      expect(nextAudioTimelineStartMs(const []), 0);
    });

    test('places the next clip after the last audio end', () {
      const tracks = [
        AudioTrack(
          id: 'a',
          sourcePath: '/a.wav',
          sourceDurationMs: 2000,
          trimEndMs: 2000,
        ),
        AudioTrack(
          id: 'b',
          sourcePath: '/b.wav',
          sourceDurationMs: 1500,
          trimEndMs: 1500,
          timelineStartMs: 2000,
        ),
      ];
      expect(nextAudioTimelineStartMs(tracks), 3500);
    });
  });

  group('splitAudioTrackAtPlayhead', () {
    test('splits a clip at the playhead and keeps timeline alignment', () {
      const track = AudioTrack(
        id: 'a',
        sourcePath: '/a.wav',
        sourceDurationMs: 8000,
        trimEndMs: 8000,
        timelineStartMs: 1000,
      );
      final split = splitAudioTrackAtPlayhead(
        track: track,
        playheadTimelineMs: 3000,
      );
      expect(split, isNotNull);
      expect(split!.left.trimEndMs, 2000);
      expect(split.left.timelineStartMs, 1000);
      expect(split.right.trimStartMs, 2000);
      expect(split.right.timelineStartMs, 3000);
      expect(split.right.id, isNot(track.id));
    });

    test('rejects a playhead outside the clip', () {
      const track = AudioTrack(
        id: 'a',
        sourcePath: '/a.wav',
        sourceDurationMs: 4000,
        trimEndMs: 4000,
      );
      expect(
        splitAudioTrackAtPlayhead(track: track, playheadTimelineMs: 0),
        isNull,
      );
    });
  });

  group('audioPlaybackVolumeAtTimeline', () {
    test('applies mute, fade in, and fade out', () {
      const track = AudioTrack(
        id: 'a',
        sourcePath: '/a.wav',
        sourceDurationMs: 4000,
        trimEndMs: 4000,
        volume: 1,
        fadeInMs: 1000,
        fadeOutMs: 1000,
      );
      expect(audioPlaybackVolumeAtTimeline(track: track, timelineMs: 0), 0);
      expect(
        audioPlaybackVolumeAtTimeline(track: track, timelineMs: 500),
        closeTo(0.5, 0.01),
      );
      expect(
        audioPlaybackVolumeAtTimeline(track: track, timelineMs: 2000),
        1,
      );
      expect(
        audioPlaybackVolumeAtTimeline(track: track, timelineMs: 3500),
        closeTo(0.5, 0.01),
      );
      expect(
        audioPlaybackVolumeAtTimeline(
          track: track.copyWith(muted: true),
          timelineMs: 2000,
        ),
        0,
      );
    });
  });

  group('audioTrimByStartHandle', () {
    test('moves the left edge and keeps the right edge aligned', () {
      const track = AudioTrack(
        id: 'a',
        sourcePath: '/a.wav',
        sourceDurationMs: 8000,
        trimEndMs: 8000,
        timelineStartMs: 0,
      );
      final next = audioTrimByStartHandle(
        track: track,
        trimStartMs: 0,
        trimEndMs: 8000,
        timelineStartMs: 0,
        deltaTimelineMs: 1000,
      );
      expect(next.timelineStartMs, 1000);
      expect(next.trimStartMs, 1000);
      expect(next.trimEndMs, 8000);
    });
  });

  group('stickerTrimByStartHandle', () {
    test('moves the left edge and keeps the right edge aligned', () {
      const layer = StickerLayer(
        id: 's',
        stickerId: 'st',
        timelineStartMs: 0,
        durationMs: 3000,
        trimEndMs: 3000,
      );
      final next = stickerTrimByStartHandle(
        layer: layer,
        trimStartMs: 0,
        trimEndMs: 3000,
        timelineStartMs: 0,
        deltaTimelineMs: 1000,
        projectDurationMs: 10000,
      );
      expect(next.timelineStartMs, 1000);
      expect(next.durationMs, 2000);
      expect(next.trimStartMs, 0);
      expect(next.trimEndMs, 2000);
    });

    test('rejects a negative duration and start before 0', () {
      const layer = StickerLayer(
        id: 's',
        stickerId: 'st',
        timelineStartMs: 0,
        durationMs: 3000,
        trimEndMs: 3000,
      );
      final next = stickerTrimByStartHandle(
        layer: layer,
        trimStartMs: 0,
        trimEndMs: 3000,
        timelineStartMs: 0,
        deltaTimelineMs: -5000,
        projectDurationMs: 10000,
      );
      expect(next.timelineStartMs, 0);
      expect(next.durationMs, greaterThanOrEqualTo(kMinTrimDurationMs));
    });
  });

  group('stickerTrimByEndHandle', () {
    test('extends duration without moving the start', () {
      const layer = StickerLayer(
        id: 's',
        stickerId: 'st',
        timelineStartMs: 1000,
        durationMs: 3000,
        trimEndMs: 3000,
      );
      final next = stickerTrimByEndHandle(
        layer: layer,
        trimStartMs: 0,
        trimEndMs: 3000,
        timelineStartMs: 1000,
        deltaTimelineMs: 1500,
        projectDurationMs: 10000,
      );
      expect(next.timelineStartMs, 1000);
      expect(next.durationMs, 4500);
    });

    test('clamps the end to the project duration', () {
      const layer = StickerLayer(
        id: 's',
        stickerId: 'st',
        timelineStartMs: 8000,
        durationMs: 3000,
        trimEndMs: 3000,
      );
      final next = stickerTrimByEndHandle(
        layer: layer,
        trimStartMs: 0,
        trimEndMs: 3000,
        timelineStartMs: 8000,
        deltaTimelineMs: 5000,
        projectDurationMs: 10000,
      );
      expect(next.timelineStartMs, 8000);
      expect(next.durationMs, 2000);
    });

    test('enforces a minimum duration', () {
      const layer = StickerLayer(
        id: 's',
        stickerId: 'st',
        timelineStartMs: 0,
        durationMs: 3000,
        trimEndMs: 3000,
      );
      final next = stickerTrimByEndHandle(
        layer: layer,
        trimStartMs: 0,
        trimEndMs: 3000,
        timelineStartMs: 0,
        deltaTimelineMs: -10000,
        projectDurationMs: 10000,
      );
      expect(next.durationMs, kMinTrimDurationMs);
    });
  });

  group('stickerVisibleAtTimeline', () {
    test('hides the sticker outside its duration', () {
      const layer = StickerLayer(
        id: 's',
        stickerId: 'st',
        timelineStartMs: 1000,
        durationMs: 2000,
        trimEndMs: 2000,
      );
      expect(stickerVisibleAtTimeline(layer: layer, timelineMs: 999), isFalse);
      expect(stickerVisibleAtTimeline(layer: layer, timelineMs: 1000), isTrue);
      expect(stickerVisibleAtTimeline(layer: layer, timelineMs: 2999), isTrue);
      expect(stickerVisibleAtTimeline(layer: layer, timelineMs: 3000), isFalse);
    });
  });

  group('audioTrackAtTimeline', () {
    test('returns the last overlapping clip', () {
      const music = AudioTrack(
        id: 'm',
        sourcePath: '/m.wav',
        sourceDurationMs: 4000,
        trimEndMs: 4000,
        timelineStartMs: 0,
      );
      const sfx = AudioTrack(
        id: 's',
        sourcePath: '/s.wav',
        sourceDurationMs: 500,
        trimEndMs: 500,
        timelineStartMs: 1000,
      );
      expect(
        audioTrackAtTimeline(tracks: const [music, sfx], timelineMs: 1200)?.id,
        's',
      );
      expect(
        audioTrackAtTimeline(tracks: const [music, sfx], timelineMs: 3000)?.id,
        'm',
      );
      expect(
        audioTrackAtTimeline(tracks: const [music, sfx], timelineMs: 5000),
        isNull,
      );
    });
  });

  group('loop and duck helpers', () {
    test('loop extends audible span to video end', () {
      const track = AudioTrack(
        id: 'm',
        sourcePath: '/m.wav',
        sourceDurationMs: 2000,
        trimEndMs: 2000,
        loop: true,
      );
      expect(audioTimelineSpanMs(track, videoEndMs: 8000), 8000);
      expect(
        audioTracksAtTimeline(
          tracks: const [track],
          timelineMs: 5000,
          videoEndMs: 8000,
        ),
        isNotEmpty,
      );
      expect(audioSourceMsAtTimeline(track: track, timelineMs: 5000), 1000);
    });

    test('ducks music volume under voiceover', () {
      const music = AudioTrack(
        id: 'm',
        sourcePath: '/m.wav',
        sourceDurationMs: 4000,
        trimEndMs: 4000,
        volume: 1,
      );
      expect(
        audioPlaybackVolumeAtTimeline(
          track: music,
          timelineMs: 500,
          duckUnderVoiceover: true,
        ),
        closeTo(kVoiceoverDuckFactor, 0.001),
      );
    });
  });

  group('previewAudioNeedsSeek', () {
    test('forceSeek and scrubbing always seek', () {
      expect(
        previewAudioNeedsSeek(
          driftMs: 0,
          playing: false,
          scrubbing: false,
          forceSeek: true,
          nowMs: 1000,
        ),
        isTrue,
      );
      expect(
        previewAudioNeedsSeek(
          driftMs: 0,
          playing: true,
          scrubbing: true,
          forceSeek: false,
          nowMs: 1000,
        ),
        isTrue,
      );
    });

    test('paused playback does not seek on drift', () {
      expect(
        previewAudioNeedsSeek(
          driftMs: 900,
          playing: false,
          scrubbing: false,
          forceSeek: false,
          nowMs: 1000,
        ),
        isFalse,
      );
    });

    test('small drift while playing does not seek', () {
      expect(
        previewAudioNeedsSeek(
          driftMs: 100,
          playing: true,
          scrubbing: false,
          forceSeek: false,
          nowMs: 1000,
        ),
        isFalse,
      );
    });

    test('large drift respects seek cooldown', () {
      expect(
        previewAudioNeedsSeek(
          driftMs: 400,
          playing: true,
          scrubbing: false,
          forceSeek: false,
          nowMs: 1000,
          lastSeekMs: 1000,
        ),
        isFalse,
      );
      expect(
        previewAudioNeedsSeek(
          driftMs: 400,
          playing: true,
          scrubbing: false,
          forceSeek: false,
          nowMs: 1600,
          lastSeekMs: 1000,
        ),
        isTrue,
      );
    });
  });
}
