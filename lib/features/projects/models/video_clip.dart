// A single video clip on the editor timeline (local sandbox file).

import 'dart:io';
import 'dart:math';

import 'chroma_key_state.dart';
import 'clip_filter_state.dart';
import 'clip_keyframe.dart';
import 'clip_marker.dart';
import 'clip_transition.dart';

/// One imported video segment on the timeline.
///
/// [lane] `0` = main filmstrip (sequential). `1+` = B-roll / overlay track
/// (free timeline placement, composited like PIP).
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
    this.speedCurve = 'none',
    this.speedCurveMid = 0.45,
    this.reversed = false,
    this.reversedCachePath,
    this.privacyBlur = false,
    this.privacyBlurCachePath,
    this.rotation = 0,
    this.flipHorizontal = false,
    this.thumbnailPath,
    this.originalFileName,
    this.cropZoom = 0,
    this.cropOffsetX = 0,
    this.cropOffsetY = 0,
    this.cropAspectKey,
    this.transitionType,
    this.transitionDurationMs = 500,
    this.filter = const ClipFilterState(),
    this.chromaKey = const ChromaKeyState(),
    this.lane = 0,
    this.opacity = 1.0,
    this.overlayX = 0.55,
    this.overlayY = 0.55,
    this.overlayScale = 1.0,
    this.keyframes = const [],
    this.markers = const [],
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
      speedCurve: json['speedCurve'] as String? ?? 'none',
      speedCurveMid:
          ((json['speedCurveMid'] as num?)?.toDouble() ?? 0.45).clamp(0.25, 1.6),
      reversed: json['reversed'] as bool? ?? false,
      reversedCachePath: json['reversedCachePath'] as String?,
      privacyBlur: json['privacyBlur'] as bool? ?? false,
      privacyBlurCachePath: json['privacyBlurCachePath'] as String?,
      rotation: json['rotation'] as int? ?? 0,
      flipHorizontal: json['flipHorizontal'] as bool? ?? false,
      thumbnailPath: json['thumbnailPath'] as String?,
      originalFileName: json['originalFileName'] as String?,
      cropZoom: zoom.clamp(-50, 50),
      cropOffsetX: (json['cropOffsetX'] as num?)?.toDouble() ?? 0,
      cropOffsetY: (json['cropOffsetY'] as num?)?.toDouble() ?? 0,
      cropAspectKey: json['cropAspectKey'] as String?,
      transitionType: json['transitionType'] as String?,
      transitionDurationMs: json['transitionDurationMs'] as int? ?? 500,
      filter: ClipFilterState.fromLegacyClipJson(json),
      chromaKey: ChromaKeyState.fromJson(
        json['chromaKey'] is Map
            ? Map<String, dynamic>.from(json['chromaKey'] as Map)
            : null,
      ),
      lane: json['lane'] as int? ?? 0,
      opacity: ((json['opacity'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 1.0),
      overlayX: (json['overlayX'] as num?)?.toDouble() ?? 0.55,
      overlayY: (json['overlayY'] as num?)?.toDouble() ?? 0.55,
      overlayScale:
          ((json['overlayScale'] as num?)?.toDouble() ?? 1.0).clamp(0.2, 3.0),
      keyframes: _keyframesFromJson(json['keyframes']),
      markers: _markersFromJson(json['markers']),
    );
  }

  static List<ClipTransformKeyframe> _keyframesFromJson(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map<String, dynamic>)
          ClipTransformKeyframe.fromJson(item)
        else if (item is Map)
          ClipTransformKeyframe.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  static List<ClipMarker> _markersFromJson(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map<String, dynamic>)
          ClipMarker.fromJson(item)
        else if (item is Map)
          ClipMarker.fromJson(Map<String, dynamic>.from(item)),
    ];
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

  /// Playback speed multiplier (1.0 = normal). Range 0.25…4.
  final double speed;

  /// Named speed curve (`none`, `montage`, `bullet`, `jumpCut`, `hero`, `custom`).
  final String speedCurve;

  /// Mid-peak factor for [speedCurve] == `custom` (0.25…1.6).
  final double speedCurveMid;

  /// When true, the clip plays backwards (export + baked preview cache).
  final bool reversed;

  /// Local MP4 of the trimmed segment already reversed (preview only).
  final String? reversedCachePath;

  /// When true, export reads from [privacyBlurCachePath] instead of
  /// [sourcePath] — a static face-detected (or center-fallback) blurred
  /// region baked in once via ffmpeg, not live per-frame tracking.
  final bool privacyBlur;

  /// Baked blurred-region video file; null until [privacyBlur] has been
  /// turned on and successfully baked at least once.
  final String? privacyBlurCachePath;

  /// Clockwise rotation in degrees (0, 90, 180, 270).
  final int rotation;

  /// Horizontal mirror (InShot-style Flip).
  final bool flipHorizontal;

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

  /// Colour-key background removal, applied on export.
  final ChromaKeyState chromaKey;

  /// Timeline lane: `0` main (sequential), `1+` B-roll overlay.
  final int lane;

  /// Static opacity when [keyframes] is empty (0…1).
  final double opacity;

  /// B-roll window X (−1…1), used when [lane] >= 1.
  final double overlayX;

  /// B-roll window Y (−1…1), used when [lane] >= 1.
  final double overlayY;

  /// B-roll window scale, used when [lane] >= 1.
  final double overlayScale;

  /// Optional motion / opacity keyframes (relative to visible start).
  final List<ClipTransformKeyframe> keyframes;

  /// Chapter / cue markers (ms relative to clip timeline start).
  final List<ClipMarker> markers;

  /// True when this clip lives on an overlay / B-roll lane.
  bool get isBroll => lane > 0;

  /// Transform at [localMs] within the visible clip span.
  ClipTransformSample transformAt(int localMs) {
    return sampleClipTransform(
      keyframes: keyframes,
      localMs: localMs,
      fallback: ClipTransformSample(
        x: overlayX,
        y: overlayY,
        scale: overlayScale,
        rotationDeg: rotation.toDouble(),
        opacity: opacity,
      ),
    );
  }

  /// Preview / decode path: reversed bake when available, else original.
  String get playbackSourcePath {
    if (playsReversedBake) {
      return reversedCachePath!.trim();
    }
    return sourcePath;
  }

  /// File export should read: the baked privacy-blur video when it exists,
  /// else the original source. The bake covers the same timeline as the
  /// source, so trims/speed apply to it unchanged.
  String get exportSourcePath {
    final cache = privacyBlurCachePath?.trim();
    if (privacyBlur && cache != null && cache.isNotEmpty) {
      try {
        if (File(cache).existsSync()) return cache;
      } catch (_) {}
    }
    return sourcePath;
  }

  /// True when preview should treat the file as a full 0…span reverse bake.
  bool get playsReversedBake {
    if (!reversed) return false;
    final cache = reversedCachePath?.trim();
    if (cache == null || cache.isEmpty) return false;
    try {
      final file = File(cache);
      return file.existsSync() && file.lengthSync() > 1024;
    } catch (_) {
      return false;
    }
  }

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
    // Curves modulate around [speed]; duration uses average shape.
    final curveAvg = _averageCurveForDuration(speedCurve, speedCurveMid);
    final effective = (factor * curveAvg).clamp(0.25, 4.0);
    return (span / effective).round();
  }

  static double _averageCurveForDuration(String curve, double mid) {
    if (curve.isEmpty || curve == 'none') return 1.0;
    // Lightweight inline average (mirrors speed_curve.dart; keep model free
    // of editor imports).
    const n = 32;
    var sum = 0.0;
    for (var i = 0; i < n; i++) {
      final p = (i + 0.5) / n;
      sum += switch (curve) {
        'montage' => 0.55 + 0.95 * _sinPi(p),
        'bullet' => 1.55 + 0.45 * _sinPi(p * 4),
        'jumpCut' => p < 0.33
            ? 0.75
            : p < 0.66
                ? 2.15
                : 0.95,
        'hero' => 1.35 - 0.95 * _sinPi(p),
        'custom' => 1.0 + (mid.clamp(0.25, 1.6) - 1.0) * _sinPi(p),
        _ => 1.0,
      };
    }
    return sum / n;
  }

  static double _sinPi(double x) => sin(x * pi);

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
      'speedCurve': speedCurve,
      'speedCurveMid': speedCurveMid,
      'reversed': reversed,
      if (reversedCachePath != null) 'reversedCachePath': reversedCachePath,
      'privacyBlur': privacyBlur,
      if (privacyBlurCachePath != null) 'privacyBlurCachePath': privacyBlurCachePath,
      'rotation': rotation,
      'flipHorizontal': flipHorizontal,
      'cropZoom': cropZoom,
      'cropOffsetX': cropOffsetX,
      'cropOffsetY': cropOffsetY,
      if (cropAspectKey != null) 'cropAspectKey': cropAspectKey,
      if (transitionType != null) 'transitionType': transitionType,
      'transitionDurationMs': transitionDurationMs,
      'filter': filter.toJson(),
      if (chromaKey != ChromaKeyState.off) 'chromaKey': chromaKey.toJson(),
      if (thumbnailPath != null) 'thumbnailPath': thumbnailPath,
      if (originalFileName != null) 'originalFileName': originalFileName,
      if (lane != 0) 'lane': lane,
      if (opacity != 1.0) 'opacity': opacity,
      if (isBroll) 'overlayX': overlayX,
      if (isBroll) 'overlayY': overlayY,
      if (isBroll) 'overlayScale': overlayScale,
      if (keyframes.isNotEmpty)
        'keyframes': [for (final k in keyframes) k.toJson()],
      if (markers.isNotEmpty)
        'markers': [for (final m in markers) m.toJson()],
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
    String? speedCurve,
    double? speedCurveMid,
    bool? reversed,
    String? reversedCachePath,
    bool clearReversedCachePath = false,
    bool? privacyBlur,
    String? privacyBlurCachePath,
    bool clearPrivacyBlurCachePath = false,
    int? rotation,
    bool? flipHorizontal,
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
    ChromaKeyState? chromaKey,
    double? tint,
    int? lane,
    double? opacity,
    double? overlayX,
    double? overlayY,
    double? overlayScale,
    List<ClipTransformKeyframe>? keyframes,
    List<ClipMarker>? markers,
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
      speedCurve: speedCurve ?? this.speedCurve,
      speedCurveMid: speedCurveMid ?? this.speedCurveMid,
      reversed: reversed ?? this.reversed,
      reversedCachePath: clearReversedCachePath
          ? null
          : (reversedCachePath ?? this.reversedCachePath),
      privacyBlur: privacyBlur ?? this.privacyBlur,
      privacyBlurCachePath: clearPrivacyBlurCachePath
          ? null
          : (privacyBlurCachePath ?? this.privacyBlurCachePath),
      rotation: rotation ?? this.rotation,
      flipHorizontal: flipHorizontal ?? this.flipHorizontal,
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
      chromaKey: chromaKey ?? this.chromaKey,
      lane: lane ?? this.lane,
      opacity: opacity ?? this.opacity,
      overlayX: overlayX ?? this.overlayX,
      overlayY: overlayY ?? this.overlayY,
      overlayScale: overlayScale ?? this.overlayScale,
      keyframes: keyframes ?? this.keyframes,
      markers: markers ?? this.markers,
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
