// Builds FFmpeg filter_complex graphs that mix timeline [AudioTrack]s.

import '../../projects/models/audio_track.dart';
import 'audio_fx.dart';
import 'clip_speed_export.dart';

/// One audio input that should be mixed onto the exported video.
class TimelineAudioMixInput {
  const TimelineAudioMixInput({
    required this.path,
    required this.filter,
  });

  final String path;
  final String filter;
}

/// Filter + extra file inputs for mixing [tracks] onto a video (input 0).
({String filterComplex, List<String> extraInputPaths})?
    buildTimelineAudioMix({
  required List<AudioTrack> tracks,
  required bool includeOriginalVideoAudio,
  double originalVolume = 1.0,
  bool originalDenoise = false,
  bool originalVoiceEnhance = false,
  double originalPitchSemitones = 0,
  String originalVoiceEffect = 'none',
  int videoEndMs = 0,
  bool autoDuck = true,
}) {
  final duckWindows =
      autoDuck ? voiceoverDuckWindows(tracks) : const <({int startMs, int endMs})>[];
  final inputs = <TimelineAudioMixInput>[];
  for (final track in tracks) {
    if (track.muted || track.visibleDurationMs <= 0) continue;
    final filter = _trackFilter(
      track,
      inputIndex: inputs.length + 1,
      duckWindows: duckWindows,
      videoEndMs: videoEndMs,
    );
    if (filter == null) continue;
    inputs.add(TimelineAudioMixInput(path: track.sourcePath, filter: filter));
  }

  final originalVol = originalVolume.clamp(0.0, 1.0);
  final keepOriginal = includeOriginalVideoAudio;
  if (inputs.isEmpty && !keepOriginal) return null;

  final parts = <String>[];
  final mixLabels = <String>[];
  if (keepOriginal) {
    final fx = originalAudioFxFilter(
      denoise: originalDenoise,
      voiceEnhance: originalVoiceEnhance,
      pitchSemitones: originalPitchSemitones,
      voiceEffect: originalVoiceEffect,
    );
    final originalChain = <String>[
      'aformat=sample_fmts=fltp:sample_rates=44100:channel_layouts=stereo',
      if (fx != null) fx,
      'volume=${originalVol.toStringAsFixed(3)}',
    ];
    parts.add('[0:a]${originalChain.join(',')}[va]');
    mixLabels.add('[va]');
  }
  for (var i = 0; i < inputs.length; i++) {
    parts.add(inputs[i].filter);
    mixLabels.add('[a$i]');
  }
  if (mixLabels.isEmpty) return null;
  if (mixLabels.length == 1) {
    parts.add('${mixLabels.first}anull[aout]');
  } else {
    parts.add(
      '${mixLabels.join()}amix=inputs=${mixLabels.length}:duration=first:dropout_transition=0:normalize=0[aout]',
    );
  }
  return (
    filterComplex: parts.join(';'),
    extraInputPaths: inputs.map((e) => e.path).toList(),
  );
}

String? _trackFilter(
  AudioTrack track, {
  required int inputIndex,
  List<({int startMs, int endMs})> duckWindows = const [],
  int videoEndMs = 0,
}) {
  final speed = track.speed <= 0 ? 1.0 : track.speed;
  if (speed < 0.5 || speed > 2.0) return null;
  final startSec = (track.trimStartMs / 1000).toStringAsFixed(3);
  final endSec = (track.effectiveTrimEndMs / 1000).toStringAsFixed(3);
  final delayMs = track.timelineStartMs < 0 ? 0 : track.timelineStartMs;
  final vol = track.volume.clamp(0.0, 1.0);
  final cycleMs = track.visibleDurationMs;
  final fadeInSec = (track.fadeInMs.clamp(0, cycleMs) / 1000).toStringAsFixed(3);
  final fadeOutMs = track.fadeOutMs.clamp(0, cycleMs);
  final fadeOutSec = (fadeOutMs / 1000).toStringAsFixed(3);
  final fadeOutStartSec =
      ((cycleMs - fadeOutMs) / 1000).toStringAsFixed(3);

  final chain = <String>[
    'atrim=start=$startSec:end=$endSec',
    'asetpts=PTS-STARTPTS',
    if ((speed - 1.0).abs() > 0.01) buildAtempoChain(speed),
    ...audioFxFilterParts(track),
    'volume=${vol.toStringAsFixed(3)}',
    if (track.fadeInMs > 0) 'afade=t=in:st=0:d=$fadeInSec',
    if (fadeOutMs > 0) 'afade=t=out:st=$fadeOutStartSec:d=$fadeOutSec',
  ];

  if (track.loop && videoEndMs > 0) {
    final spanMs = audioTimelineSpanMs(track, videoEndMs: videoEndMs);
    if (spanMs > cycleMs + 40 && cycleMs > 0) {
      final cycleSamples = (cycleMs * 44.1).round().clamp(1, 1 << 28);
      final loops = (spanMs / cycleMs).ceil() - 1;
      if (loops > 0) {
        chain.add('aloop=loop=$loops:size=$cycleSamples');
        chain.add('atrim=0:${(spanMs / 1000).toStringAsFixed(3)}');
        chain.add('asetpts=PTS-STARTPTS');
      }
    }
  }

  final spanForDuck = audioTimelineSpanMs(track, videoEndMs: videoEndMs);
  final duck = duckVolumeFilter(
    track: track,
    voiceoverWindows: duckWindows,
    spanMs: spanForDuck,
  );
  if (duck != null) chain.add(duck);

  chain.addAll([
    'adelay=$delayMs:all=1',
    'aformat=sample_fmts=fltp:sample_rates=44100:channel_layouts=stereo',
  ]);
  return '[$inputIndex:a]${chain.join(',')}[a${inputIndex - 1}]';
}
