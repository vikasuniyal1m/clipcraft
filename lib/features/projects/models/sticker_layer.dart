// Sticker layer model for timeline and canvas rendering.

import 'dart:math' as math;

import 'motion_track_point.dart';

/// Compositing mode for a sticker against the video (Flutter [BlendMode]).
enum StickerBlendMode {
  normal,
  screen,
  multiply,
  overlay,
}

/// Parses a saved blend mode name; unknown values become [StickerBlendMode.normal].
StickerBlendMode parseStickerBlendMode(String? value) {
  if (value == null || value.isEmpty) return StickerBlendMode.normal;
  for (final mode in StickerBlendMode.values) {
    if (mode.name == value) return mode;
  }
  return StickerBlendMode.normal;
}

/// Display label for [StickerBlendMode].
String stickerBlendModeLabel(StickerBlendMode mode) {
  switch (mode) {
    case StickerBlendMode.normal:
      return 'Normal';
    case StickerBlendMode.screen:
      return 'Screen';
    case StickerBlendMode.multiply:
      return 'Multiply';
    case StickerBlendMode.overlay:
      return 'Overlay';
  }
}

/// A sticker layer that can be added to the project timeline.
class StickerLayer {
  const StickerLayer({
    required this.id,
    required this.stickerId,
    required this.timelineStartMs,
    this.durationMs = 3000,
    this.trimStartMs = 0,
    this.trimEndMs,
    this.x = 0.0,
    this.y = 0.0,
    this.scale = 1.0,
    this.rotation = 0,
    this.opacity = 1.0,
    this.blendMode = StickerBlendMode.normal,
    this.glyph,
    this.sourcePath,
    this.isAnimated = false,
    this.lottieAssetPath,
    this.inAnimation = 'none',
    this.inAnimationDurationMs = 500,
    this.outAnimation = 'none',
    this.outAnimationDurationMs = 500,
    this.loopAnimation = 'none',
    this.loopAnimationDurationMs = 1000,
    this.trackClipId,
    this.motionTrackTarget,
    this.motionTrackPoints = const [],
  });

  /// Generates a unique ID for a new sticker layer.
  static String newId() {
    final random = math.Random.secure();
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final randomPart = random.nextInt(1000000).toString().padLeft(6, '0');
    return 'sticker_$timestamp$randomPart';
  }

  /// Returns an id that is not present in [existingIds].
  static String uniqueId(Iterable<String> existingIds) {
    final used = existingIds.toSet();
    for (var i = 0; i < 32; i++) {
      final id = newId();
      if (!used.contains(id)) return id;
    }
    return 'sticker_${DateTime.now().microsecondsSinceEpoch}_${used.length}';
  }

  static double _offsetAxis(double value, double offset) {
    final shifted = value + offset;
    if (shifted <= 1.0 && shifted >= -1.0) return shifted;
    final opposite = value - offset;
    if (opposite <= 1.0 && opposite >= -1.0) return opposite;
    return value.clamp(-1.0, 1.0);
  }

  /// Copies this layer with a new [id] and a slight canvas offset.
  ///
  /// Source, transform, duration, opacity, and any animation fields on this
  /// model are preserved via [copyWith].
  StickerLayer duplicated({
    required String id,
    double offset = 0.08,
  }) {
    return copyWith(
      id: id,
      x: _offsetAxis(x, offset),
      y: _offsetAxis(y, offset),
    );
  }

  /// Parses sticker layer JSON from a saved project file.
  factory StickerLayer.fromJson(Map<String, dynamic> json) {
    final durationMs = json['durationMs'] as int? ?? 3000;
    return StickerLayer(
      id: json['id'] as String,
      stickerId: json['stickerId'] as String,
      timelineStartMs: json['timelineStartMs'] as int? ?? 0,
      durationMs: durationMs,
      trimStartMs: json['trimStartMs'] as int? ?? 0,
      trimEndMs: json['trimEndMs'] as int? ?? durationMs,
      x: (json['x'] as num?)?.toDouble() ?? 0.0,
      y: (json['y'] as num?)?.toDouble() ?? 0.0,
      scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
      rotation: json['rotation'] as int? ?? 0,
      opacity: ((json['opacity'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 1.0),
      blendMode: parseStickerBlendMode(json['blendMode'] as String?),
      glyph: json['glyph'] as String?,
      sourcePath: json['sourcePath'] as String?,
      isAnimated: json['isAnimated'] as bool? ?? false,
      lottieAssetPath: json['lottieAssetPath'] as String?,
      inAnimation: json['inAnimation'] as String? ?? 'none',
      inAnimationDurationMs: json['inAnimationDurationMs'] as int? ?? 500,
      outAnimation: json['outAnimation'] as String? ?? 'none',
      outAnimationDurationMs: json['outAnimationDurationMs'] as int? ?? 500,
      loopAnimation: json['loopAnimation'] as String? ?? 'none',
      loopAnimationDurationMs: json['loopAnimationDurationMs'] as int? ?? 1000,
      trackClipId: json['trackClipId'] as String?,
      motionTrackTarget: json['motionTrackTarget'] as String?,
      motionTrackPoints: _motionPointsFromJson(json['motionTrackPoints']),
    );
  }

  static List<MotionTrackPoint> _motionPointsFromJson(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map<String, dynamic>) MotionTrackPoint.fromJson(item),
    ];
  }

  /// Unique identifier for the layer.
  final String id;

  /// Reference to the sticker in the catalog.
  final String stickerId;

  /// Start position on timeline in milliseconds.
  final int timelineStartMs;

  /// Total duration in milliseconds.
  final int durationMs;

  /// Trim start offset in milliseconds.
  final int trimStartMs;

  /// Trim end offset in milliseconds (null = full duration).
  final int? trimEndMs;

  /// Normalized X position (-1.0 to 1.0).
  final double x;

  /// Normalized Y position (-1.0 to 1.0).
  final double y;

  /// Scale factor (1.0 = default size).
  final double scale;

  /// Rotation in degrees (-180 to 180).
  final int rotation;

  /// Opacity (0.0 = 0%, 1.0 = 100%).
  final double opacity;

  /// How this sticker composites over the video. Default is [StickerBlendMode.normal].
  final StickerBlendMode blendMode;

  /// Unicode glyph when this layer is an emoji sticker.
  final String? glyph;

  /// File path or URL for image/GIF stickers.
  final String? sourcePath;

  /// True when [sourcePath] is an animated GIF.
  final bool isAnimated;

  /// Bundled asset path of a Lottie (vector) animation, e.g.
  /// `assets/lottie/star_spin.json` — mutually exclusive with
  /// [glyph]/[sourcePath]; see [isLottie].
  final String? lottieAssetPath;

  /// In animation type (`none`, `fade`, `slideUp`/`Down`/`Left`/`Right`, `zoom`, `pop`).
  final String inAnimation;

  /// In animation duration in milliseconds.
  final int inAnimationDurationMs;

  /// Out animation type (same as in, except no `pop`).
  final String outAnimation;

  /// Out animation duration in milliseconds.
  final int outAnimationDurationMs;

  /// Loop/emphasis animation (`none`, `pulse`, `bounce`, `shake`).
  final String loopAnimation;

  /// Loop animation duration in milliseconds.
  final int loopAnimationDurationMs;

  /// When set, sticker follows that video clip's keyframe / B-roll motion.
  final String? trackClipId;

  /// Baked pose target: `hand`, `body`, `face`, or null.
  final String? motionTrackTarget;

  /// Absolute-timeline pose samples (preferred over clip keyframe follow).
  final List<MotionTrackPoint> motionTrackPoints;

  /// True when pose path and/or clip follow is attached.
  bool get isMotionTracked =>
      motionTrackPoints.isNotEmpty ||
      (trackClipId != null && trackClipId!.trim().isNotEmpty);

  /// True when this layer should render as emoji text.
  bool get isEmoji => glyph != null && glyph!.isNotEmpty;

  /// True when this layer should play as a GIF.
  bool get isGif =>
      isAnimated && sourcePath != null && sourcePath!.isNotEmpty && !isEmoji;

  /// True when this layer should render as a looping Lottie animation.
  bool get isLottie => lottieAssetPath != null && lottieAssetPath!.isNotEmpty;

  /// Effective trim end time (defaults to full duration if not set).
  int get effectiveTrimEndMs => trimEndMs ?? durationMs;

  /// Visible duration after trim.
  int get visibleDurationMs => effectiveTrimEndMs - trimStartMs;

  /// End position on the timeline (start + visible duration).
  int get timelineEndMs => timelineStartMs + visibleDurationMs;

  /// Serializes to project JSON.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'stickerId': stickerId,
      'timelineStartMs': timelineStartMs,
      'durationMs': durationMs,
      'trimStartMs': trimStartMs,
      'trimEndMs': trimEndMs,
      'x': x,
      'y': y,
      'scale': scale,
      'rotation': rotation,
      'opacity': opacity,
      'blendMode': blendMode.name,
      'glyph': glyph,
      'sourcePath': sourcePath,
      'isAnimated': isAnimated,
      if (lottieAssetPath != null) 'lottieAssetPath': lottieAssetPath,
      'inAnimation': inAnimation,
      'inAnimationDurationMs': inAnimationDurationMs,
      'outAnimation': outAnimation,
      'outAnimationDurationMs': outAnimationDurationMs,
      'loopAnimation': loopAnimation,
      'loopAnimationDurationMs': loopAnimationDurationMs,
      if (trackClipId != null) 'trackClipId': trackClipId,
      if (motionTrackTarget != null) 'motionTrackTarget': motionTrackTarget,
      if (motionTrackPoints.isNotEmpty)
        'motionTrackPoints': [
          for (final p in motionTrackPoints) p.toJson(),
        ],
    };
  }

  /// Returns a copy with optional overrides.
  StickerLayer copyWith({
    String? id,
    String? stickerId,
    int? timelineStartMs,
    int? durationMs,
    int? trimStartMs,
    int? trimEndMs,
    double? x,
    double? y,
    double? scale,
    int? rotation,
    double? opacity,
    StickerBlendMode? blendMode,
    String? glyph,
    String? sourcePath,
    bool? isAnimated,
    String? lottieAssetPath,
    String? inAnimation,
    int? inAnimationDurationMs,
    String? outAnimation,
    int? outAnimationDurationMs,
    String? loopAnimation,
    int? loopAnimationDurationMs,
    String? trackClipId,
    bool clearTrackClipId = false,
    String? motionTrackTarget,
    bool clearMotionTrackTarget = false,
    List<MotionTrackPoint>? motionTrackPoints,
    bool clearMotionTrackPoints = false,
  }) {
    return StickerLayer(
      id: id ?? this.id,
      stickerId: stickerId ?? this.stickerId,
      timelineStartMs: timelineStartMs ?? this.timelineStartMs,
      durationMs: durationMs ?? this.durationMs,
      trimStartMs: trimStartMs ?? this.trimStartMs,
      trimEndMs: trimEndMs ?? this.trimEndMs,
      x: x ?? this.x,
      y: y ?? this.y,
      scale: scale ?? this.scale,
      rotation: rotation ?? this.rotation,
      opacity: opacity ?? this.opacity,
      blendMode: blendMode ?? this.blendMode,
      glyph: glyph ?? this.glyph,
      sourcePath: sourcePath ?? this.sourcePath,
      isAnimated: isAnimated ?? this.isAnimated,
      lottieAssetPath: lottieAssetPath ?? this.lottieAssetPath,
      inAnimation: inAnimation ?? this.inAnimation,
      inAnimationDurationMs:
          inAnimationDurationMs ?? this.inAnimationDurationMs,
      outAnimation: outAnimation ?? this.outAnimation,
      outAnimationDurationMs:
          outAnimationDurationMs ?? this.outAnimationDurationMs,
      loopAnimation: loopAnimation ?? this.loopAnimation,
      loopAnimationDurationMs:
          loopAnimationDurationMs ?? this.loopAnimationDurationMs,
      trackClipId: clearTrackClipId ? null : (trackClipId ?? this.trackClipId),
      motionTrackTarget: clearMotionTrackTarget
          ? null
          : (motionTrackTarget ?? this.motionTrackTarget),
      motionTrackPoints: clearMotionTrackPoints
          ? const []
          : (motionTrackPoints ?? this.motionTrackPoints),
    );
  }
}
