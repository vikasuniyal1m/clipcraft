/// One sample on a baked body/hand/face motion path (canvas −1…1).
class MotionTrackPoint {
  const MotionTrackPoint({
    required this.timeMs,
    required this.x,
    required this.y,
  });

  factory MotionTrackPoint.fromJson(Map<String, dynamic> json) {
    return MotionTrackPoint(
      timeMs: json['timeMs'] as int? ?? 0,
      x: (json['x'] as num?)?.toDouble() ?? 0,
      y: (json['y'] as num?)?.toDouble() ?? 0,
    );
  }

  /// Absolute timeline time for this sample.
  final int timeMs;

  /// Normalized canvas X (−1 left … +1 right).
  final double x;

  /// Normalized canvas Y (−1 top … +1 bottom).
  final double y;

  Map<String, dynamic> toJson() => {
        'timeMs': timeMs,
        'x': x,
        'y': y,
      };
}

/// Landmark target for [MotionTrackPoint] baking.
abstract final class MotionTrackTargets {
  static const hand = 'hand';
  static const body = 'body';
  static const face = 'face';

  static const all = <String>[hand, body, face];

  static bool isValid(String? value) =>
      value != null && all.contains(value.trim());
}
