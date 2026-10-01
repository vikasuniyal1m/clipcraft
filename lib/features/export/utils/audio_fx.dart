// Shared FFmpeg audio FX fragments: denoise, pitch, bass, duck, loop.

import 'dart:math' as math;

import '../../editor/utils/timeline_layout.dart';
import '../../projects/models/audio_track.dart';
import 'clip_speed_export.dart';

export '../../editor/utils/timeline_layout.dart' show
    audioTimelineSpanMs,
    kVoiceoverDuckFactor,
    timelineHasVoiceover,
    videoTimelineEndMs,
    voiceoverDuckWindows;

/// Hum / room-noise cleanup used on original audio, VO, and per-clip denoise.
const String kDenoiseAudioFilter = 'highpass=f=200,afftdn=nr=12';

/// Independent pitch shift that keeps duration (asetrate + compensating atempo).
String? pitchShiftFilter(double semitones) {
  if (semitones.abs() < 0.05) return null;
  final clamped = semitones.clamp(-12.0, 12.0);
  final ratio = math.pow(2, clamped / 12).toDouble();
  final compensate = 1.0 / ratio;
  return 'asetrate=44100*${ratio.toStringAsFixed(5)},'
      'aresample=44100,${buildAtempoChain(compensate)}';
}

/// Bass boost 0…1 → 0…12 dB low-shelf.
String? bassBoostFilter(double amount) {
  if (amount < 0.02) return null;
  final gain = (amount.clamp(0.0, 1.0) * 12).toStringAsFixed(1);
  return 'bass=g=$gain:f=110:w=0.55';
}

/// Duck volume expression in **clip-local** seconds (after trim/speed/loop).
String? duckVolumeFilter({
  required AudioTrack track,
  required List<({int startMs, int endMs})> voiceoverWindows,
  int? spanMs,
}) {
  if (track.lane == 1 || voiceoverWindows.isEmpty) return null;
  final cycleStart = track.timelineStartMs;
  final span = spanMs ?? track.visibleDurationMs;
  if (span <= 0) return null;

  final parts = <String>[];
  for (final window in voiceoverWindows) {
    final localStart = window.startMs - cycleStart;
    final localEnd = window.endMs - cycleStart;
    if (localEnd <= 0 || localStart >= span) continue;
    final a = (localStart.clamp(0, span) / 1000).toStringAsFixed(3);
    final b = (localEnd.clamp(0, span) / 1000).toStringAsFixed(3);
    if (a == b) continue;
    parts.add('between(t,$a,$b)');
  }
  if (parts.isEmpty) return null;
  return "volume='if(${parts.join('+')},$kVoiceoverDuckFactor,1)'";
}

/// Extra FFmpeg fragment for voice-changer presets that need more than a
/// plain pitch shift (`chipmunk`/`deep` are pitch-only and need nothing
/// here — the preset UI just sets [AudioTrack.pitchSemitones] directly).
String? voiceEffectFilter(String voiceEffect) {
  switch (voiceEffect) {
    case 'robot':
      // Choppy amplitude modulation reads as a classic "robot" voice.
      return 'tremolo=f=30:d=0.65';
    case 'echo':
      return 'aecho=0.8:0.85:45:0.35';
    default:
      return null;
  }
}

/// FX chain for one processed cycle (no trim/delay/loop/duck).
List<String> audioFxFilterParts(AudioTrack track) {
  final parts = <String>[];
  if (track.denoise) parts.add(kDenoiseAudioFilter);
  final pitch = pitchShiftFilter(track.pitchSemitones);
  if (pitch != null) parts.add(pitch);
  final bass = bassBoostFilter(track.bassBoost);
  if (bass != null) parts.add(bass);
  final voiceFx = voiceEffectFilter(track.voiceEffect);
  if (voiceFx != null) parts.add(voiceFx);
  return parts;
}

/// True when [track] is music that should duck under VO.
bool trackShouldDuck(
  AudioTrack track,
  List<({int startMs, int endMs})> duckWindows, {
  int videoEndMs = 0,
}) {
  return duckVolumeFilter(
        track: track,
        voiceoverWindows: duckWindows,
        spanMs: audioTimelineSpanMs(track, videoEndMs: videoEndMs),
      ) !=
      null;
}
