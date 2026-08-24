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
    this.denoise = false,
    this.originalFileName,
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
      denoise: json['denoise'] as bool? ?? false,
      originalFileName: json['originalFileName'] as String?,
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

  /// Soft denoise toggle (UI flag until native denoise lands).
  final bool denoise;

  /// Original file name when imported.
  final String? originalFileName;

  /// Effective out-point (defaults to full duration).
  int get effectiveTrimEndMs => trimEndMs ?? sourceDurationMs;

  /// Visible duration after trim (ms).
  int get visibleDurationMs {
    final span = effectiveTrimEndMs - trimStartMs;
    return span < 0 ? 0 : span;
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
      'denoise': denoise,
      if (originalFileName != null) 'originalFileName': originalFileName,
    };
  }

  /// Returns a copy with optional overrides.
  AudioTrack copyWith({
    String? sourcePath,
    int? sourceDurationMs,
    int? trimStartMs,
    int? trimEndMs,
    int? timelineStartMs,
    double? volume,
    bool? denoise,
    String? originalFileName,
  }) {
    return AudioTrack(
      id: id,
      sourcePath: sourcePath ?? this.sourcePath,
      sourceDurationMs: sourceDurationMs ?? this.sourceDurationMs,
      trimStartMs: trimStartMs ?? this.trimStartMs,
      trimEndMs: trimEndMs ?? this.trimEndMs,
      timelineStartMs: timelineStartMs ?? this.timelineStartMs,
      volume: volume ?? this.volume,
      denoise: denoise ?? this.denoise,
      originalFileName: originalFileName ?? this.originalFileName,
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
