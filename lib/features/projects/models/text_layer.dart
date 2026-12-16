// A text layer on the editor timeline.

import 'dart:math';

import '../../editor/models/caption_word.dart';
import 'motion_track_point.dart';

/// A text overlay on the video timeline.
class TextLayer {
  /// Creates a [TextLayer].
  const TextLayer({
    required this.id,
    required this.text,
    required this.timelineStartMs,
    this.durationMs = 3000,
    this.trimStartMs = 0,
    this.trimEndMs,
    this.x = 0.0,
    this.y = 0.0,
    this.scale = 1.0,
    this.rotation = 0,
    this.color = '#FFFFFF',
    this.fontSize = 24,
    this.fontFamily = 'Roboto',
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.backgroundColor = '#00000000',
    this.opacity = 1.0,
    this.strokeColor = '#00000000',
    this.strokeWidth = 0,
    this.shadowEnabled = false,
    this.shadowColor = '#80000000',
    this.shadowOpacity = 0.5,
    this.shadowBlur = 4,
    this.alignment = 'left',
    // Legacy single animation support (deprecated but kept for compatibility)
    this.animationType = 'none',
    this.animationDurationMs = 500,
    // New multi-animation support
    this.inAnimation = 'none',
    this.inAnimationDurationMs = 500,
    this.outAnimation = 'none',
    this.outAnimationDurationMs = 500,
    this.loopAnimation = 'none',
    this.loopAnimationDurationMs = 1000,
    this.isCaption = false,
    this.words = const [],
    this.trackClipId,
    this.motionTrackTarget,
    this.motionTrackPoints = const [],
  });

  /// Parses text layer JSON from a saved project file.
  factory TextLayer.fromJson(Map<String, dynamic> json) {
    final durationMs = json['durationMs'] as int? ?? 3000;
    return TextLayer(
      id: json['id'] as String,
      text: json['text'] as String,
      timelineStartMs: json['timelineStartMs'] as int? ?? 0,
      durationMs: durationMs,
      trimStartMs: json['trimStartMs'] as int? ?? 0,
      trimEndMs: json['trimEndMs'] as int? ?? durationMs,
      x: (json['x'] as num?)?.toDouble() ?? 0.0,
      y: (json['y'] as num?)?.toDouble() ?? 0.0,
      scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
      rotation: json['rotation'] as int? ?? 0,
      color: json['color'] as String? ?? '#FFFFFF',
      fontSize: json['fontSize'] as int? ?? 24,
      fontFamily: json['fontFamily'] as String? ?? 'Roboto',
      bold: json['bold'] as bool? ?? false,
      italic: json['italic'] as bool? ?? false,
      underline: json['underline'] as bool? ?? false,
      backgroundColor: json['backgroundColor'] as String? ?? '#00000000',
      opacity: (json['opacity'] as num?)?.toDouble() ?? 1.0,
      strokeColor: json['strokeColor'] as String? ?? '#00000000',
      strokeWidth: json['strokeWidth'] as int? ?? 0,
      shadowEnabled: json['shadowEnabled'] as bool? ?? false,
      shadowColor: json['shadowColor'] as String? ?? '#80000000',
      shadowOpacity: (json['shadowOpacity'] as num?)?.toDouble() ?? 0.5,
      shadowBlur: json['shadowBlur'] as int? ?? 4,
      alignment: json['alignment'] as String? ?? 'left',
      // Legacy single animation support (deprecated but kept for compatibility)
      animationType: json['animationType'] as String? ?? 'none',
      animationDurationMs: json['animationDurationMs'] as int? ?? 500,
      // New multi-animation support
      inAnimation: json['inAnimation'] as String? ?? 'none',
      inAnimationDurationMs: json['inAnimationDurationMs'] as int? ?? 500,
      outAnimation: json['outAnimation'] as String? ?? 'none',
      outAnimationDurationMs: json['outAnimationDurationMs'] as int? ?? 500,
      loopAnimation: json['loopAnimation'] as String? ?? 'none',
      loopAnimationDurationMs: json['loopAnimationDurationMs'] as int? ?? 1000,
      isCaption: json['isCaption'] as bool? ?? false,
      words: _wordsFromJson(json['words']),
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

  static List<CaptionWord> _wordsFromJson(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map<String, dynamic>)
          CaptionWord.fromJson(item)
        else if (item is Map)
          CaptionWord.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  /// Stable text layer id.
  final String id;

  /// The text content.
  final String text;

  /// Position on the timeline (ms).
  final int timelineStartMs;

  /// Duration in milliseconds.
  final int durationMs;

  /// Trim start time in milliseconds (within the layer).
  final int trimStartMs;

  /// Trim end time in milliseconds (within the layer), or null for full duration.
  final int? trimEndMs;

  /// Horizontal position on canvas (normalized -1 to 1).
  final double x;

  /// Vertical position on canvas (normalized -1 to 1).
  final double y;

  /// Scale multiplier.
  final double scale;

  /// Clockwise rotation in degrees.
  final int rotation;

  /// Text color in hex format.
  final String color;

  /// Font size in pixels.
  final int fontSize;

  /// Font family name.
  final String fontFamily;

  /// Bold text style.
  final bool bold;

  /// Italic text style.
  final bool italic;

  /// Underline text style.
  final bool underline;

  /// Background color in hex format (ARGB).
  final String backgroundColor;

  /// Text opacity (0.0 to 1.0).
  final double opacity;

  /// Stroke/outline color in hex format (ARGB).
  final String strokeColor;

  /// Stroke width in pixels.
  final int strokeWidth;

  /// Whether shadow is enabled.
  final bool shadowEnabled;

  /// Shadow color in hex format (ARGB).
  final String shadowColor;

  /// Shadow opacity (0.0 to 1.0).
  final double shadowOpacity;

  /// Shadow blur radius in pixels.
  final int shadowBlur;

  /// Text alignment ('left', 'center', 'right').
  final String alignment;

  /// Legacy single animation type ('none', 'fade', 'slide', 'scale', 'typewriter').
  /// Deprecated but kept for compatibility.
  final String animationType;

  /// Legacy single animation duration in milliseconds.
  /// Deprecated but kept for compatibility.
  final int animationDurationMs;

  /// In animation type ('none', 'fade', 'slideUp', 'slideDown', 'slideLeft', 'slideRight', 'zoom', 'pop').
  final String inAnimation;

  /// In animation duration in milliseconds.
  final int inAnimationDurationMs;

  /// Out animation type ('none', 'fade', 'slideUp', 'slideDown', 'slideLeft', 'slideRight', 'zoom').
  final String outAnimation;

  /// Out animation duration in milliseconds.
  final int outAnimationDurationMs;

  /// Loop/emphasis animation type ('none', 'pulse', 'bounce', 'shake').
  final String loopAnimation;

  /// Loop animation duration in milliseconds.
  final int loopAnimationDurationMs;

  /// True when Auto Caption generated this layer.
  ///
  /// Lets the AI tool replace or clear its own captions without touching text
  /// the user typed by hand.
  final bool isCaption;

  /// Per-word timings for karaoke highlight (absolute timeline ms).
  ///
  /// Empty for hand-typed text or captions from engines without word marks.
  final List<CaptionWord> words;

  /// When set, layer position follows that video clip's keyframe / B-roll motion.
  final String? trackClipId;

  /// Baked pose target: `hand`, `body`, `face`, or null.
  final String? motionTrackTarget;

  /// Absolute-timeline pose samples (preferred over clip keyframe follow).
  final List<MotionTrackPoint> motionTrackPoints;

  /// Whether karaoke word highlight can run for this layer.
  bool get hasKaraokeWords => isCaption && words.isNotEmpty;

  /// Whether motion tracking is attached (pose path and/or clip follow).
  bool get isMotionTracked =>
      motionTrackPoints.isNotEmpty ||
      (trackClipId != null && trackClipId!.trim().isNotEmpty);

  /// Effective trim end time (defaults to full duration if not set).
  int get effectiveTrimEndMs => trimEndMs ?? durationMs;

  /// Visible duration after trim.
  int get visibleDurationMs => effectiveTrimEndMs - trimStartMs;

  /// End position on timeline.
  int get timelineEndMs => timelineStartMs + durationMs;

  /// Serializes to project JSON.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'text': text,
      'timelineStartMs': timelineStartMs,
      'durationMs': durationMs,
      'trimStartMs': trimStartMs,
      'trimEndMs': trimEndMs,
      'x': x,
      'y': y,
      'scale': scale,
      'rotation': rotation,
      'color': color,
      'fontSize': fontSize,
      'fontFamily': fontFamily,
      'bold': bold,
      'italic': italic,
      'underline': underline,
      'backgroundColor': backgroundColor,
      'opacity': opacity,
      'strokeColor': strokeColor,
      'strokeWidth': strokeWidth,
      'shadowEnabled': shadowEnabled,
      'shadowColor': shadowColor,
      'shadowOpacity': shadowOpacity,
      'shadowBlur': shadowBlur,
      'alignment': alignment,
      // Legacy single animation support (deprecated but kept for compatibility)
      'animationType': animationType,
      'animationDurationMs': animationDurationMs,
      // New multi-animation support
      'inAnimation': inAnimation,
      'inAnimationDurationMs': inAnimationDurationMs,
      'outAnimation': outAnimation,
      'outAnimationDurationMs': outAnimationDurationMs,
      'loopAnimation': loopAnimation,
      'loopAnimationDurationMs': loopAnimationDurationMs,
      if (isCaption) 'isCaption': true,
      if (words.isNotEmpty)
        'words': [for (final word in words) word.toJson()],
      if (trackClipId != null) 'trackClipId': trackClipId,
      if (motionTrackTarget != null) 'motionTrackTarget': motionTrackTarget,
      if (motionTrackPoints.isNotEmpty)
        'motionTrackPoints': [
          for (final p in motionTrackPoints) p.toJson(),
        ],
    };
  }

  /// Returns a copy with optional overrides.
  TextLayer copyWith({
    String? id,
    String? text,
    int? timelineStartMs,
    int? durationMs,
    int? trimStartMs,
    int? trimEndMs,
    double? x,
    double? y,
    double? scale,
    int? rotation,
    String? color,
    int? fontSize,
    String? fontFamily,
    bool? bold,
    bool? italic,
    bool? underline,
    String? backgroundColor,
    double? opacity,
    String? strokeColor,
    int? strokeWidth,
    bool? shadowEnabled,
    String? shadowColor,
    double? shadowOpacity,
    int? shadowBlur,
    String? alignment,
    // Legacy single animation support (deprecated but kept for compatibility)
    String? animationType,
    int? animationDurationMs,
    // New multi-animation support
    String? inAnimation,
    int? inAnimationDurationMs,
    String? outAnimation,
    int? outAnimationDurationMs,
    String? loopAnimation,
    int? loopAnimationDurationMs,
    bool? isCaption,
    List<CaptionWord>? words,
    String? trackClipId,
    bool clearTrackClipId = false,
    String? motionTrackTarget,
    bool clearMotionTrackTarget = false,
    List<MotionTrackPoint>? motionTrackPoints,
    bool clearMotionTrackPoints = false,
  }) {
    return TextLayer(
      id: id ?? this.id,
      text: text ?? this.text,
      timelineStartMs: timelineStartMs ?? this.timelineStartMs,
      durationMs: durationMs ?? this.durationMs,
      trimStartMs: trimStartMs ?? this.trimStartMs,
      trimEndMs: trimEndMs ?? this.trimEndMs,
      x: x ?? this.x,
      y: y ?? this.y,
      scale: scale ?? this.scale,
      rotation: rotation ?? this.rotation,
      color: color ?? this.color,
      fontSize: fontSize ?? this.fontSize,
      fontFamily: fontFamily ?? this.fontFamily,
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      underline: underline ?? this.underline,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      opacity: opacity ?? this.opacity,
      strokeColor: strokeColor ?? this.strokeColor,
      strokeWidth: strokeWidth ?? this.strokeWidth,
      shadowEnabled: shadowEnabled ?? this.shadowEnabled,
      shadowColor: shadowColor ?? this.shadowColor,
      shadowOpacity: shadowOpacity ?? this.shadowOpacity,
      shadowBlur: shadowBlur ?? this.shadowBlur,
      alignment: alignment ?? this.alignment,
      // Legacy single animation support (deprecated but kept for compatibility)
      animationType: animationType ?? this.animationType,
      animationDurationMs: animationDurationMs ?? this.animationDurationMs,
      // New multi-animation support
      inAnimation: inAnimation ?? this.inAnimation,
      inAnimationDurationMs: inAnimationDurationMs ?? this.inAnimationDurationMs,
      outAnimation: outAnimation ?? this.outAnimation,
      outAnimationDurationMs: outAnimationDurationMs ?? this.outAnimationDurationMs,
      loopAnimation: loopAnimation ?? this.loopAnimation,
      loopAnimationDurationMs: loopAnimationDurationMs ?? this.loopAnimationDurationMs,
      isCaption: isCaption ?? this.isCaption,
      words: words ?? this.words,
      trackClipId: clearTrackClipId ? null : (trackClipId ?? this.trackClipId),
      motionTrackTarget: clearMotionTrackTarget
          ? null
          : (motionTrackTarget ?? this.motionTrackTarget),
      motionTrackPoints: clearMotionTrackPoints
          ? const []
          : (motionTrackPoints ?? this.motionTrackPoints),
    );
  }

  /// Generates a UUID-style text layer id.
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
