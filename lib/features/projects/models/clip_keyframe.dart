// Timed transform samples for video clip motion / opacity.

/// One keyframe on a [VideoClip] (time relative to the clip's visible start).
class ClipTransformKeyframe {
  /// Creates a [ClipTransformKeyframe].
  const ClipTransformKeyframe({
    required this.timeMs,
    this.x = 0,
    this.y = 0,
    this.scale = 1,
    this.rotationDeg = 0,
    this.opacity = 1,
  });

  /// Parses from project JSON.
  factory ClipTransformKeyframe.fromJson(Map<String, dynamic> json) {
    return ClipTransformKeyframe(
      timeMs: json['timeMs'] as int? ?? 0,
      x: (json['x'] as num?)?.toDouble() ?? 0,
      y: (json['y'] as num?)?.toDouble() ?? 0,
      scale: (json['scale'] as num?)?.toDouble() ?? 1,
      rotationDeg: (json['rotationDeg'] as num?)?.toDouble() ?? 0,
      opacity: ((json['opacity'] as num?)?.toDouble() ?? 1).clamp(0.0, 1.0),
    );
  }

  /// Milliseconds from the start of the clip's visible span.
  final int timeMs;

  /// Normalized overlay X (−1…1). Main-lane clips usually stay at 0.
  final double x;

  /// Normalized overlay Y (−1…1).
  final double y;

  /// Scale multiplier (1 = default).
  final double scale;

  /// Continuous rotation in degrees (overlay / B-roll).
  final double rotationDeg;

  /// Layer opacity (0…1).
  final double opacity;

  Map<String, dynamic> toJson() => {
        'timeMs': timeMs,
        'x': x,
        'y': y,
        'scale': scale,
        'rotationDeg': rotationDeg,
        'opacity': opacity,
      };

  ClipTransformKeyframe copyWith({
    int? timeMs,
    double? x,
    double? y,
    double? scale,
    double? rotationDeg,
    double? opacity,
  }) {
    return ClipTransformKeyframe(
      timeMs: timeMs ?? this.timeMs,
      x: x ?? this.x,
      y: y ?? this.y,
      scale: scale ?? this.scale,
      rotationDeg: rotationDeg ?? this.rotationDeg,
      opacity: opacity ?? this.opacity,
    );
  }
}

/// Interpolated transform at a moment in a clip.
class ClipTransformSample {
  const ClipTransformSample({
    required this.x,
    required this.y,
    required this.scale,
    required this.rotationDeg,
    required this.opacity,
  });

  final double x;
  final double y;
  final double scale;
  final double rotationDeg;
  final double opacity;
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

/// Samples [keyframes] (or [fallback]) at [localMs] within the clip.
ClipTransformSample sampleClipTransform({
  required List<ClipTransformKeyframe> keyframes,
  required int localMs,
  required ClipTransformSample fallback,
}) {
  if (keyframes.isEmpty) return fallback;
  final sorted = [...keyframes]..sort((a, b) => a.timeMs.compareTo(b.timeMs));
  if (localMs <= sorted.first.timeMs) {
    final k = sorted.first;
    return ClipTransformSample(
      x: k.x,
      y: k.y,
      scale: k.scale,
      rotationDeg: k.rotationDeg,
      opacity: k.opacity,
    );
  }
  if (localMs >= sorted.last.timeMs) {
    final k = sorted.last;
    return ClipTransformSample(
      x: k.x,
      y: k.y,
      scale: k.scale,
      rotationDeg: k.rotationDeg,
      opacity: k.opacity,
    );
  }
  for (var i = 0; i < sorted.length - 1; i++) {
    final a = sorted[i];
    final b = sorted[i + 1];
    if (localMs >= a.timeMs && localMs <= b.timeMs) {
      final span = (b.timeMs - a.timeMs).clamp(1, 1 << 30);
      final t = ((localMs - a.timeMs) / span).clamp(0.0, 1.0);
      return ClipTransformSample(
        x: _lerp(a.x, b.x, t),
        y: _lerp(a.y, b.y, t),
        scale: _lerp(a.scale, b.scale, t),
        rotationDeg: _lerp(a.rotationDeg, b.rotationDeg, t),
        opacity: _lerp(a.opacity, b.opacity, t),
      );
    }
  }
  return fallback;
}
