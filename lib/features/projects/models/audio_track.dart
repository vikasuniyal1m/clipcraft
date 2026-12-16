// A music / BGM clip on the editor audio track (local sandbox file).

import 'dart:math';

/// One imported audio segment (Music tool).
class AudioTrack {
  /// Creates an [AudioTrack].
  const AudioTrack({
    required this.id,
    required this.sourcePath,
    required this.sourceDurationMs,
    this.trimStartMs = 0,
    this.trimEndMs,
    this.timelineStartMs = 0,
    this.volume = 1.0,
    this.muted = false,
    this.fadeInMs = 0,
    this.fadeOutMs = 0,
    this.speed = 1.0,
    this.denoise = false,
    this.voiceEnhance = false,
    this.pitchSemitones = 0,
    this.bassBoost = 0,
    this.midBoost = 0,
    this.trebleBoost = 0,
    this.loudnessNormalize = false,
    this.loop = false,
    this.lane = 0,
    this.originalFileName,
    this.voiceEffect = 'none',
  });

  /// Parses track JSON from a saved project file.
  factory AudioTrack.fromJson(Map<String, dynamic> json) {
    final duration = json['sourceDurationMs'] as int? ?? 0;
    return AudioTrack(
      id: json['id'] as String,
      sourcePath: json['sourcePath'] as String,
      sourceDurationMs: duration,
      trimStartMs: json['trimStartMs'] as int? ?? 0,
      trimEndMs: json['trimEndMs'] as int? ?? duration,
      timelineStartMs: json['timelineStartMs'] as int? ?? 0,
      volume: (json['volume'] as num?)?.toDouble() ?? 1.0,
      muted: json['muted'] as bool? ?? false,
      fadeInMs: json['fadeInMs'] as int? ?? 0,
      fadeOutMs: json['fadeOutMs'] as int? ?? 0,
      speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
      denoise: json['denoise'] as bool? ?? false,
      voiceEnhance: json['voiceEnhance'] as bool? ?? false,
      pitchSemitones: (json['pitchSemitones'] as num?)?.toDouble() ?? 0,
      bassBoost: (json['bassBoost'] as num?)?.toDouble() ?? 0,
      midBoost: (json['midBoost'] as num?)?.toDouble() ?? 0,
      trebleBoost: (json['trebleBoost'] as num?)?.toDouble() ?? 0,
      loudnessNormalize: json['loudnessNormalize'] as bool? ?? false,
      loop: json['loop'] as bool? ?? false,
      lane: json['lane'] as int? ?? 0,
      originalFileName: json['originalFileName'] as String?,
      voiceEffect: json['voiceEffect'] as String? ?? 'none',
    );
  }

  /// Stable track id.
  final String id;

  /// Absolute path to the copied audio file in app sandbox.
  final String sourcePath;

  /// Full media duration in milliseconds.
  final int sourceDurationMs;

  /// Trim in-point relative to [sourcePath] (ms).
  final int trimStartMs;

  /// Trim out-point relative to [sourcePath] (ms).
  final int? trimEndMs;

  /// Position on the timeline (ms).
  final int timelineStartMs;

  /// Playback volume (0…1).
  final double volume;

  /// When true, playback volume is forced to 0.
  final bool muted;

  /// Fade-in length on the timeline (ms).
  final int fadeInMs;

  /// Fade-out length on the timeline (ms).
  final int fadeOutMs;

  /// Playback speed multiplier (1.0 = normal).
  final double speed;

  /// Hum / room-noise cleanup (baked into preview + export).
  final bool denoise;

  /// Pro Voice Enhance (presence EQ + stronger denoise + loudness). Takes
  /// priority over [denoise] so the highpass stage is never applied twice.
  final bool voiceEnhance;

  /// Independent pitch shift in semitones (−12…+12). Does not change speed.
  final double pitchSemitones;

  /// Low-shelf boost (0…1).
  final double bassBoost;

  /// Mid peaking EQ (0…1 → 0…8 dB @ ~1 kHz).
  final double midBoost;

  /// High-shelf / treble boost (0…1 → 0…10 dB @ ~6 kHz).
  final double trebleBoost;

  /// When true, apply `dynaudnorm` for even loudness (skipped if Voice Enhance).
  final bool loudnessNormalize;

  /// When true, the trimmed cycle repeats until the video lane ends.
  final bool loop;

  /// Timeline sub-lane: `0` = music / extracted audio, `1` = voiceover.
  final int lane;

  /// Original file name when imported.
  final String? originalFileName;

  /// Voice-changer preset id: `none`, `chipmunk`, `deep`, `robot`, `echo`.
  /// Chipmunk/deep are pitch presets applied via [pitchSemitones]; robot/echo
  /// add their own FFmpeg filter on top (see `audio_fx.dart`).
  final String voiceEffect;

  /// Effective out-point (defaults to full duration).
  int get effectiveTrimEndMs => trimEndMs ?? sourceDurationMs;

  /// Source duration kept after trim (ms).
  int get trimmedSourceDurationMs {
    final span = effectiveTrimEndMs - trimStartMs;
    return span < 0 ? 0 : span;
  }

  /// Visible duration after trim and speed (ms).
  int get visibleDurationMs {
    final span = trimmedSourceDurationMs;
    if (span <= 0) return 0;
    final factor = speed <= 0 ? 1.0 : speed;
    return (span / factor).round();
  }

  /// Display title for UI.
  String get displayName {
    final name = originalFileName?.trim();
    if (name != null && name.isNotEmpty) return name;
    return 'Music';
  }

  /// Serializes to project JSON.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sourcePath': sourcePath,
      'sourceDurationMs': sourceDurationMs,
      'trimStartMs': trimStartMs,
      'trimEndMs': effectiveTrimEndMs,
      'timelineStartMs': timelineStartMs,
      'volume': volume,
      'muted': muted,
      'fadeInMs': fadeInMs,
      'fadeOutMs': fadeOutMs,
      'speed': speed,
      'denoise': denoise,
      'voiceEnhance': voiceEnhance,
      'pitchSemitones': pitchSemitones,
      'bassBoost': bassBoost,
      'midBoost': midBoost,
      'trebleBoost': trebleBoost,
      'loudnessNormalize': loudnessNormalize,
      'loop': loop,
      'lane': lane,
      if (originalFileName != null) 'originalFileName': originalFileName,
      'voiceEffect': voiceEffect,
    };
  }

  /// Returns a copy with optional overrides.
  AudioTrack copyWith({
    String? id,
    String? sourcePath,
    int? sourceDurationMs,
    int? trimStartMs,
    int? trimEndMs,
    int? timelineStartMs,
    double? volume,
    bool? muted,
    int? fadeInMs,
    int? fadeOutMs,
    double? speed,
    bool? denoise,
    bool? voiceEnhance,
    double? pitchSemitones,
    double? bassBoost,
    double? midBoost,
    double? trebleBoost,
    bool? loudnessNormalize,
    bool? loop,
    int? lane,
    String? originalFileName,
    String? voiceEffect,
  }) {
    return AudioTrack(
      id: id ?? this.id,
      sourcePath: sourcePath ?? this.sourcePath,
      sourceDurationMs: sourceDurationMs ?? this.sourceDurationMs,
      trimStartMs: trimStartMs ?? this.trimStartMs,
      trimEndMs: trimEndMs ?? this.trimEndMs,
      timelineStartMs: timelineStartMs ?? this.timelineStartMs,
      volume: volume ?? this.volume,
      muted: muted ?? this.muted,
      fadeInMs: fadeInMs ?? this.fadeInMs,
      fadeOutMs: fadeOutMs ?? this.fadeOutMs,
      speed: speed ?? this.speed,
      denoise: denoise ?? this.denoise,
      voiceEnhance: voiceEnhance ?? this.voiceEnhance,
      pitchSemitones: pitchSemitones ?? this.pitchSemitones,
      bassBoost: bassBoost ?? this.bassBoost,
      midBoost: midBoost ?? this.midBoost,
      trebleBoost: trebleBoost ?? this.trebleBoost,
      loudnessNormalize: loudnessNormalize ?? this.loudnessNormalize,
      loop: loop ?? this.loop,
      lane: lane ?? this.lane,
      originalFileName: originalFileName ?? this.originalFileName,
      voiceEffect: voiceEffect ?? this.voiceEffect,
    );
  }

  /// Generates a UUID-style track id.
  static String newId() {
    final random = Random.secure();
    String hex(int byteCount) {
      return List.generate(
        byteCount,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
    }

    return '${hex(4)}-${hex(2)}-${hex(2)}-${hex(2)}-${hex(6)}';
  }
}
