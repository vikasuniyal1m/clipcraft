import 'package:flutter_starter_kit/features/export/utils/timeline_audio_mix.dart';
import 'package:flutter_starter_kit/features/projects/models/audio_track.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('skips muted tracks and builds adelay/trim/volume', () {
    const tracks = [
      AudioTrack(
        id: 'a',
        sourcePath: '/a.m4a',
        sourceDurationMs: 4000,
        trimStartMs: 500,
        trimEndMs: 2500,
        timelineStartMs: 1000,
        volume: 0.5,
        fadeInMs: 200,
        fadeOutMs: 200,
        speed: 1,
      ),
      AudioTrack(
        id: 'b',
        sourcePath: '/b.m4a',
        sourceDurationMs: 1000,
        muted: true,
      ),
    ];
    final mix = buildTimelineAudioMix(
      tracks: tracks,
      includeOriginalVideoAudio: true,
    );
    expect(mix, isNotNull);
    expect(mix!.extraInputPaths, ['/a.m4a']);
    expect(mix.filterComplex, contains('[0:a]'));
    expect(mix.filterComplex, contains('atrim=start=0.500:end=2.500'));
    expect(mix.filterComplex, contains('adelay=1000:all=1'));
    expect(mix.filterComplex, contains('volume=0.500'));
    expect(mix.filterComplex, contains('amix=inputs=2'));
  });

  test('applies original volume and denoise on track 1', () {
    const tracks = [
      AudioTrack(
        id: 'a',
        sourcePath: '/a.m4a',
        sourceDurationMs: 1000,
        volume: 0.8,
      ),
    ];
    final mix = buildTimelineAudioMix(
      tracks: tracks,
      includeOriginalVideoAudio: true,
      originalVolume: 0.25,
      originalDenoise: true,
    );
    expect(mix, isNotNull);
    expect(mix!.filterComplex, contains('highpass=f=200'));
    expect(mix.filterComplex, contains('afftdn=nr=12'));
    expect(mix.filterComplex, contains('volume=0.250'));
  });

  test('applies per-clip denoise pitch bass and duck', () {
    const tracks = [
      AudioTrack(
        id: 'music',
        sourcePath: '/m.m4a',
        sourceDurationMs: 4000,
        denoise: true,
        bassBoost: 0.5,
        lane: 0,
      ),
      AudioTrack(
        id: 'vo',
        sourcePath: '/v.m4a',
        sourceDurationMs: 1000,
        timelineStartMs: 500,
        lane: 1,
        volume: 1,
      ),
    ];
    final mix = buildTimelineAudioMix(
      tracks: tracks,
      includeOriginalVideoAudio: false,
      autoDuck: true,
    );
    expect(mix, isNotNull);
    expect(mix!.filterComplex, contains('highpass=f=200'));
    expect(mix.filterComplex, contains('bass=g='));
    expect(mix.filterComplex, contains('volume=\'if('));
  });

  test('applies zero original volume instead of dropping the input', () {
    const tracks = [
      AudioTrack(
        id: 'a',
        sourcePath: '/a.m4a',
        sourceDurationMs: 1000,
      ),
    ];
    final mix = buildTimelineAudioMix(
      tracks: tracks,
      includeOriginalVideoAudio: true,
      originalVolume: 0,
    );
    expect(mix, isNotNull);
    expect(mix!.filterComplex, contains('[0:a]'));
    expect(mix.filterComplex, contains('volume=0.000'));
    expect(mix.filterComplex, contains('amix=inputs=2'));
  });

  test('returns null when every track is muted', () {
    const tracks = [
      AudioTrack(
        id: 'a',
        sourcePath: '/a.m4a',
        sourceDurationMs: 1000,
        muted: true,
      ),
    ];
    expect(
      buildTimelineAudioMix(
        tracks: tracks,
        includeOriginalVideoAudio: false,
      ),
      isNull,
    );
  });
}
