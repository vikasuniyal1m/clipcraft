// A single freehand doodle stroke drawn on a [PhotoProject] — points are
// normalized (0..1) against the image canvas so the stroke scales correctly
// at any preview or export resolution.

class DoodlePoint {
  const DoodlePoint(this.x, this.y);

  factory DoodlePoint.fromJson(Map<String, dynamic> json) =>
      DoodlePoint((json['x'] as num).toDouble(), (json['y'] as num).toDouble());

  final double x;
  final double y;

  Map<String, dynamic> toJson() => {'x': x, 'y': y};
}

class DoodleStroke {
  const DoodleStroke({
    required this.points,
    required this.colorArgb,
    this.strokeWidth = 6,
  });

  factory DoodleStroke.fromJson(Map<String, dynamic> json) => DoodleStroke(
    points: (json['points'] as List)
        .map((p) => DoodlePoint.fromJson(Map<String, dynamic>.from(p as Map)))
        .toList(),
    colorArgb: json['colorArgb'] as int,
    strokeWidth: (json['strokeWidth'] as num?)?.toDouble() ?? 6,
  );

  final List<DoodlePoint> points;
  final int colorArgb;
  final double strokeWidth;

  DoodleStroke withPoint(DoodlePoint point) => DoodleStroke(
    points: [...points, point],
    colorArgb: colorArgb,
    strokeWidth: strokeWidth,
  );

  Map<String, dynamic> toJson() => {
    'points': points.map((p) => p.toJson()).toList(),
    'colorArgb': colorArgb,
    'strokeWidth': strokeWidth,
  };
}
