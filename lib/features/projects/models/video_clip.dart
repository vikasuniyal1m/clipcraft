// A single video clip on the editor timeline (local sandbox file).

import 'dart:math';

import 'clip_filter_state.dart';
import 'clip_transition.dart';

/// One imported video segment on the primary video track.
class VideoClip {
  /// Creates a [VideoClip].
  const VideoClip({
    required this.id,
    required this.sourcePath,
    required this.sourceDurationMs,
    this.trimStartMs = 0,
    this.trimEndMs,
    this.timelineStartMs = 0,
    this.speed = 1.0,
    this.rotation = 0,
    this.thumbnailPath,
    this.originalFileName,
    this.cropZoom = 0,
    this.cropOffsetX = 0,
    this.cropOffsetY = 0,
    this.cropAspectKey,
    this.transitionType,
    this.transitionDurationMs = 500,
    this.filter = const ClipFilterState(),
  });

  /// Parses clip JSON from a saved project file.
  factory VideoClip.fromJson(Map<String, dynamic> json) {
    final duration = json['sourceDurationMs'] as int? ?? 0;
    final rawZoom = json['cropZoom'];
    final zoom = rawZoom is int
        ? rawZoom
        : rawZoom is num
            ? rawZoom.round()
            : 0;
    return VideoClip(
      id: json['id'] as String,
      sourcePath: json['sourcePath'] as String,
      sourceDurationMs: duration,
      trimStartMs: json['trimStartMs'] as int? ?? 0,
      trimEndMs: json['trimEndMs'] as int? ?? duration,
      timelineStartMs: json['timelineStartMs'] as int? ?? 0,
      speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
      rotation: json['rotation'] as int? ?? 0,
      thumbnailPath: json['thumbnailPath'] as String?,
      originalFileName: json['originalFileName'] as String?,
      cropZoom: zoom.clamp(-50, 50),
      cropOffsetX: (json['cropOffsetX'] as num?)?.toDouble() ?? 0,
      cropOffsetY: (json['cropOffsetY'] as num?)?.toDouble() ?? 0,
      cropAspectKey: json['cropAspectKey'] as String?,
      transitionType: json['transitionType'] as String?,
      transitionDurationMs: json['transitionDurationMs'] as int? ?? 500,
      filter: ClipFilterState.fromLegacyClipJson(json),
    );
  }

  /// Stable clip id.
  final String id;

  /// Absolute path to the copied media file in app sandbox.
  final String sourcePath;

  /// Full media duration in milliseconds.
  final int sourceDurationMs;

  /// Trim in-point relative to [sourcePath] (ms).
  final int trimStartMs;

  /// Trim out-point relative to [sourcePath] (ms).
  final int? trimEndMs;

  /// Position on the timeline (ms).
  final int timelineStartMs;

  /// Playback speed multiplier (1.0 = normal).
  final double speed;

  /// Clockwise rotation in degrees (0, 90, 180, 270).
  final int rotation;

  /// Optional generated thumbnail path for the timeline.
  final String? thumbnailPath;

  /// Original gallery file name when imported.
  final String? originalFileName;

  /// Crop zoom (−50…+50), same language as Canvas size slider.
  final int cropZoom;

  /// Horizontal crop pan (−1…+1).
  final double cropOffsetX;

  /// Vertical crop pan (−1…+1).
  final double cropOffsetY;

  /// Stored crop aspect key (`original`, `1:1`, …) or null.
  final String? cropAspectKey;

  /// Transition into the **next** clip (`dissolve`, `fadeToBlack`, …).
  ///
  /// Ignored on the last clip. `null` / `none` = hard cut.
  final String? transitionType;

  /// Transition length in milliseconds (default 500).
  final int transitionDurationMs;

  /// Per-clip filter preset + color adjustments.
  final ClipFilterState filter;

  /// Back-compat: tint lives on [filter].
  double get tint => filter.tint;

  /// Preview scale from [cropZoom].
  double get cropPreviewZoom => 1.0 + (cropZoom / 50.0) * 0.45;

  /// Effective out-point (defaults to full duration).
  int get effectiveTrimEndMs => trimEndMs ?? sourceDurationMs;

  /// Source span kept after trim (ms).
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

  /// Whether export should xfade this clip into the next.
  bool get hasExportTransition =>
      ClipTransitionType.isExportable(transitionType);

  /// Serializes to project JSON.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sourcePath': sourcePath,
      'sourceDurationMs': sourceDurationMs,
      'trimStartMs': trimStartMs,
      'trimEndMs': effectiveTrimEndMs,
      'timelineStartMs': timelineStartMs,
      'speed': speed,
      'rotation': rotation,
      'cropZoom': cropZoom,
      'cropOffsetX': cropOffsetX,
      'cropOffsetY': cropOffsetY,
      if (cropAspectKey != null) 'cropAspectKey': cropAspectKey,
      if (transitionType != null) 'transitionType': transitionType,
      'transitionDurationMs': transitionDurationMs,
      'filter': filter.toJson(),
      if (thumbnailPath != null) 'thumbnailPath': thumbnailPath,
      if (originalFileName != null) 'originalFileName': originalFileName,
    };
  }

  /// Returns a copy with optional overrides.
  VideoClip copyWith({
    String? id,
    String? sourcePath,
    int? sourceDurationMs,
    int? trimStartMs,
    int? trimEndMs,
    int? timelineStartMs,
    double? speed,
    int? rotation,
    String? thumbnailPath,
    String? originalFileName,
    int? cropZoom,
    double? cropOffsetX,
    double? cropOffsetY,
    String? cropAspectKey,
    bool clearCropAspectKey = false,
    String? transitionType,
    int? transitionDurationMs,
    bool clearTransition = false,
    ClipFilterState? filter,
    double? tint,
  }) {
    var nextFilter = filter ?? this.filter;
    if (tint != null) {
      nextFilter = nextFilter.copyWith(tint: tint);
    }
    return VideoClip(
      id: id ?? this.id,
      sourcePath: sourcePath ?? this.sourcePath,
      sourceDurationMs: sourceDurationMs ?? this.sourceDurationMs,
      trimStartMs: trimStartMs ?? this.trimStartMs,
      trimEndMs: trimEndMs ?? this.trimEndMs,
      timelineStartMs: timelineStartMs ?? this.timelineStartMs,
      speed: speed ?? this.speed,
      rotation: rotation ?? this.rotation,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      originalFileName: originalFileName ?? this.originalFileName,
      cropZoom: cropZoom ?? this.cropZoom,
      cropOffsetX: cropOffsetX ?? this.cropOffsetX,
      cropOffsetY: cropOffsetY ?? this.cropOffsetY,
      cropAspectKey: clearCropAspectKey
          ? null
          : (cropAspectKey ?? this.cropAspectKey),
      transitionType: clearTransition
          ? null
          : (transitionType ?? this.transitionType),
      transitionDurationMs:
          transitionDurationMs ?? this.transitionDurationMs,
      filter: nextFilter,
    );
  }

  /// Generates a UUID-style clip id.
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
