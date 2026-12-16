// Picture-in-picture overlay clip on the editor timeline.

import 'dart:math' as math;

import 'chroma_key_state.dart';

/// Shape mask for a PIP window.
enum PipMask {
  none,
  rounded,
  circle,
  soft,
  /// Freehand / brush alpha mask (path stored separately when available).
  brush,
}

/// Parses a saved mask name; unknown values become [PipMask.none].
PipMask parsePipMask(String? value) {
  if (value == null || value.isEmpty) return PipMask.none;
  for (final mode in PipMask.values) {
    if (mode.name == value) return mode;
  }
  return PipMask.none;
}

/// A secondary video or image shown as a floating PIP over the main track.
class PipLayer {
  const PipLayer({
    required this.id,
    required this.sourcePath,
    required this.sourceDurationMs,
    this.trimStartMs = 0,
    this.trimEndMs,
    this.timelineStartMs = 0,
    this.durationMs,
    this.x = 0.55,
    this.y = 0.55,
    this.scale = 1.0,
    this.rotation = 0,
    this.opacity = 1.0,
    this.muted = true,
    this.isImage = false,
    this.mask = PipMask.none,
    this.maskSoftness = 0,
    this.cropInset = 0,
    this.chromaKey = const ChromaKeyState(),
    this.originalFileName,
    this.thumbnailPath,
  });

  factory PipLayer.fromJson(Map<String, dynamic> json) {
    final duration = json['sourceDurationMs'] as int? ?? 0;
    return PipLayer(
      id: json['id'] as String,
      sourcePath: json['sourcePath'] as String,
      sourceDurationMs: duration,
      trimStartMs: json['trimStartMs'] as int? ?? 0,
      trimEndMs: json['trimEndMs'] as int? ?? duration,
      timelineStartMs: json['timelineStartMs'] as int? ?? 0,
      durationMs: json['durationMs'] as int?,
      x: (json['x'] as num?)?.toDouble() ?? 0.55,
      y: (json['y'] as num?)?.toDouble() ?? 0.55,
      scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
      rotation: json['rotation'] as int? ?? 0,
      opacity: ((json['opacity'] as num?)?.toDouble() ?? 1.0).clamp(0.0, 1.0),
      muted: json['muted'] as bool? ?? true,
      isImage: json['isImage'] as bool? ?? false,
      mask: parsePipMask(json['mask'] as String?),
      maskSoftness:
          ((json['maskSoftness'] as num?)?.toDouble() ?? 0).clamp(0.0, 1.0),
      cropInset: ((json['cropInset'] as num?)?.toDouble() ?? 0).clamp(0.0, 0.4),
      chromaKey: ChromaKeyState.fromJson(
        json['chromaKey'] is Map
            ? Map<String, dynamic>.from(json['chromaKey'] as Map)
            : null,
      ),
      originalFileName: json['originalFileName'] as String?,
      thumbnailPath: json['thumbnailPath'] as String?,
    );
  }

  static String newId() {
    final random = math.Random.secure();
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final randomPart = random.nextInt(1000000).toString().padLeft(6, '0');
    return 'pip_$timestamp$randomPart';
  }

  final String id;
  final String sourcePath;
  final int sourceDurationMs;
  final int trimStartMs;
  final int? trimEndMs;
  final int timelineStartMs;

  /// Visible PIP length on the timeline; null = full trimmed source.
  final int? durationMs;

  /// Canvas Alignment-style center (−1…+1).
  final double x;
  final double y;

  /// Relative size multiplier (1.0 ≈ 30% of canvas short edge).
  final double scale;

  /// Rotation in degrees (−180…180).
  final int rotation;

  /// Opacity (0…1).
  final double opacity;

  /// When true, PIP audio is not mixed into export.
  final bool muted;

  /// True when [sourcePath] is a still image (not video).
  final bool isImage;

  /// Clip shape for the PIP window.
  final PipMask mask;

  /// Edge feather (0…1). Soft mask defaults to a mild feather when 0.
  final double maskSoftness;

  /// Uniform crop inset (0…0.4) applied to the source before cover-fit.
  final double cropInset;

  /// Colour-key background removal for this overlay, applied on export.
  final ChromaKeyState chromaKey;

  final String? originalFileName;

  /// Optional still frame for timeline / static preview.
  final String? thumbnailPath;

  int get effectiveTrimEndMs => trimEndMs ?? sourceDurationMs;

  int get trimmedSourceDurationMs {
    final span = effectiveTrimEndMs - trimStartMs;
    return span < 0 ? 0 : span;
  }

  int get visibleDurationMs {
    if (durationMs != null) {
      return durationMs!.clamp(0, isImage ? (1 << 30) : trimmedSourceDurationMs);
    }
    return isImage ? 3000 : trimmedSourceDurationMs;
  }

  int get timelineEndMs => timelineStartMs + visibleDurationMs;

  Map<String, dynamic> toJson() => {
        'id': id,
        'sourcePath': sourcePath,
        'sourceDurationMs': sourceDurationMs,
        'trimStartMs': trimStartMs,
        'trimEndMs': effectiveTrimEndMs,
        'timelineStartMs': timelineStartMs,
        if (durationMs != null) 'durationMs': durationMs,
        'x': x,
        'y': y,
        'scale': scale,
        'rotation': rotation,
        'opacity': opacity,
        'muted': muted,
        'isImage': isImage,
        'mask': mask.name,
        'maskSoftness': maskSoftness,
        'cropInset': cropInset,
        if (chromaKey != ChromaKeyState.off) 'chromaKey': chromaKey.toJson(),
        if (originalFileName != null) 'originalFileName': originalFileName,
        if (thumbnailPath != null) 'thumbnailPath': thumbnailPath,
      };

  PipLayer copyWith({
    String? id,
    String? sourcePath,
    int? sourceDurationMs,
    int? trimStartMs,
    int? trimEndMs,
    int? timelineStartMs,
    int? durationMs,
    double? x,
    double? y,
    double? scale,
    int? rotation,
    double? opacity,
    bool? muted,
    bool? isImage,
    PipMask? mask,
    double? maskSoftness,
    double? cropInset,
    ChromaKeyState? chromaKey,
    String? originalFileName,
    String? thumbnailPath,
  }) {
    return PipLayer(
      id: id ?? this.id,
      sourcePath: sourcePath ?? this.sourcePath,
      sourceDurationMs: sourceDurationMs ?? this.sourceDurationMs,
      trimStartMs: trimStartMs ?? this.trimStartMs,
      trimEndMs: trimEndMs ?? this.trimEndMs,
      timelineStartMs: timelineStartMs ?? this.timelineStartMs,
      durationMs: durationMs ?? this.durationMs,
      x: x ?? this.x,
      y: y ?? this.y,
      scale: scale ?? this.scale,
      rotation: rotation ?? this.rotation,
      opacity: opacity ?? this.opacity,
      muted: muted ?? this.muted,
      isImage: isImage ?? this.isImage,
      mask: mask ?? this.mask,
      maskSoftness: maskSoftness ?? this.maskSoftness,
      cropInset: cropInset ?? this.cropInset,
      chromaKey: chromaKey ?? this.chromaKey,
      originalFileName: originalFileName ?? this.originalFileName,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
    );
  }
}
