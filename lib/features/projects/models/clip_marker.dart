/// Timeline / clip marker (chapter cue).

class ClipMarker {
  const ClipMarker({
    required this.id,
    required this.timeMs,
    this.label = '',
  });

  factory ClipMarker.fromJson(Map<String, dynamic> json) => ClipMarker(
        id: json['id'] as String? ??
            'm_${DateTime.now().microsecondsSinceEpoch}',
        timeMs: json['timeMs'] as int? ?? 0,
        label: json['label'] as String? ?? '',
      );

  final String id;
  final int timeMs;
  final String label;

  Map<String, dynamic> toJson() => {
        'id': id,
        'timeMs': timeMs,
        'label': label,
      };

  ClipMarker copyWith({int? timeMs, String? label}) => ClipMarker(
        id: id,
        timeMs: timeMs ?? this.timeMs,
        label: label ?? this.label,
      );
}
