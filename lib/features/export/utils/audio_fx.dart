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

/// Pro Voice Enhance — highpass + stronger denoise + presence EQ + loudness
/// normalization for clearer speech on phone recordings.
const String kVoiceEnhanceAudioFilter =
    'highpass=f=100,afftdn=nr=14,equalizer=f=3000:t=q:w=1.2:g=3,dynaudnorm=f=150:g=15';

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

/// Mid boost 0…1 → 0…8 dB peaking EQ around 1 kHz.
String? midBoostFilter(double amount) {
  if (amount < 0.02) return null;
  final gain = (amount.clamp(0.0, 1.0) * 8).toStringAsFixed(1);
  return 'equalizer=f=1000:t=q:w=1.0:g=$gain';
}

/// Treble boost 0…1 → 0…10 dB high-shelf around 6 kHz.
String? trebleBoostFilter(double amount) {
  if (amount < 0.02) return null;
  final gain = (amount.clamp(0.0, 1.0) * 10).toStringAsFixed(1);
  return 'treble=g=$gain:f=6000:w=0.6';
}

/// Independent loudness normalize (when Voice Enhance is off).
String? loudnessNormalizeFilter(bool enabled) {
  if (!enabled) return null;
  return 'dynaudnorm=f=150:g=12';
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
/// plain pitch shift (`boy`/`deep` are pitch-only — UI sets pitch separately).
String? voiceEffectFilter(String voiceEffect) {
  switch (voiceEffect) {
    case 'robot':
      return 'tremolo=f=30:d=0.65';
    case 'echo':
      return 'aecho=0.8:0.85:45:0.35';
    case 'alien':
      return 'vibrato=f=8:d=0.55,aecho=0.6:0.7:30:0.25';
    case 'telephone':
      return 'highpass=f=300,lowpass=f=3400,volume=1.15';
    case 'megaphone':
      return 'highpass=f=400,equalizer=f=2000:t=q:w=1.2:g=6,acompressor=threshold=-18dB:ratio=6';
    case 'radio':
      return 'highpass=f=250,lowpass=f=4500,equalizer=f=1200:t=q:w=1.4:g=3';
    case 'electronic':
      return 'flanger=delay=8:depth=3:regen=0.4:speed=0.6';
    case 'zombie':
      return 'asetrate=44100*0.82,aresample=44100,aecho=0.7:0.75:60:0.4';
    case 'diva':
      return 'chorus=0.6:0.9:50:0.4:0.25:2';
    default:
      return null;
  }
}

/// FX chain for one processed cycle (no trim/delay/loop/duck).
///
/// [AudioTrack.voiceEnhance] supersedes basic [AudioTrack.denoise] so the
/// highpass stage is never applied twice.
List<String> audioFxFilterParts(AudioTrack track) {
  final parts = <String>[];
  if (track.voiceEnhance) {
    parts.add(kVoiceEnhanceAudioFilter);
  } else if (track.denoise) {
    parts.add(kDenoiseAudioFilter);
  }
  final pitch = pitchShiftFilter(track.pitchSemitones);
  if (pitch != null) parts.add(pitch);
  final bass = bassBoostFilter(track.bassBoost);
  if (bass != null) parts.add(bass);
  final mid = midBoostFilter(track.midBoost);
  if (mid != null) parts.add(mid);
  final treble = trebleBoostFilter(track.trebleBoost);
  if (treble != null) parts.add(treble);
  // Voice Enhance already includes dynaudnorm — don't stack it.
  if (!track.voiceEnhance) {
    final loud = loudnessNormalizeFilter(track.loudnessNormalize);
    if (loud != null) parts.add(loud);
  }
  final voiceFx = voiceEffectFilter(track.voiceEffect);
  if (voiceFx != null) parts.add(voiceFx);
  return parts;
}

/// Original soundtrack FX: Voice Enhance takes priority over basic Denoise.
///
/// Returns a single comma-joined filter fragment, or null when nothing applies.
String? originalAudioFxFilter({
  required bool denoise,
  bool voiceEnhance = false,
  double pitchSemitones = 0,
  String voiceEffect = 'none',
}) {
  final parts = <String>[];
  if (voiceEnhance) {
    parts.add(kVoiceEnhanceAudioFilter);
  } else if (denoise) {
    parts.add(kDenoiseAudioFilter);
  }
  final pitch = pitchShiftFilter(pitchSemitones);
  if (pitch != null) parts.add(pitch);
  final voice = voiceEffectFilter(voiceEffect);
  if (voice != null) parts.add(voice);
  if (parts.isEmpty) return null;
  return parts.join(',');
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
