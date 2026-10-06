// In-memory collage editing session — layout + one image path per cell,
// plus per-cell pan/zoom/rotate/flip and overall spacing/background/ratio.

import 'collage_layout.dart';

/// Per-cell crop/orientation adjustment.
///
/// [scale] >= 1 zooms in; [panX]/[panY] (-1…1) shift the crop within the
/// slack the zoom creates, so the image always stays fully covering the
/// cell (see `coverFitSrcRect`). [quarterTurns] rotates in 90° steps;
/// [flipH]/[flipV] mirror the image before rotation.
class CollageCellTransform {
  const CollageCellTransform({
    this.scale = 1.0,
    this.panX = 0.0,
    this.panY = 0.0,
    this.quarterTurns = 0,
    this.flipH = false,
    this.flipV = false,
  });

  final double scale;
  final double panX;
  final double panY;

  /// 0..3 — number of 90° clockwise turns.
  final int quarterTurns;
  final bool flipH;
  final bool flipV;

  CollageCellTransform copyWith({
    double? scale,
    double? panX,
    double? panY,
    int? quarterTurns,
    bool? flipH,
    bool? flipV,
  }) {
    return CollageCellTransform(
      scale: (scale ?? this.scale).clamp(1.0, 6.0),
      panX: (panX ?? this.panX).clamp(-1.0, 1.0),
      panY: (panY ?? this.panY).clamp(-1.0, 1.0),
      quarterTurns: (quarterTurns ?? this.quarterTurns) % 4,
      flipH: flipH ?? this.flipH,
      flipV: flipV ?? this.flipV,
    );
  }

  CollageCellTransform rotatedClockwise() =>
      copyWith(quarterTurns: (quarterTurns + 1) % 4);

  static const identity = CollageCellTransform();

  factory CollageCellTransform.fromJson(Map<String, dynamic>? json) {
    if (json == null) return identity;
    return CollageCellTransform(
      scale: (json['scale'] as num?)?.toDouble() ?? 1.0,
      panX: (json['panX'] as num?)?.toDouble() ?? 0.0,
      panY: (json['panY'] as num?)?.toDouble() ?? 0.0,
      quarterTurns: json['quarterTurns'] as int? ?? 0,
      flipH: json['flipH'] as bool? ?? false,
      flipV: json['flipV'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'scale': scale,
    'panX': panX,
    'panY': panY,
    'quarterTurns': quarterTurns,
    'flipH': flipH,
    'flipV': flipV,
  };
}

/// A single collage editing session (not persisted — export-and-discard,
/// same pattern as [PhotoProject]).
class CollageProject {
  const CollageProject({
    required this.layout,
    required this.imagePaths,
    required this.transforms,
    this.spacing = 8,
    this.backgroundColor = 0xFFFFFFFF,
    this.cornerRadius = 0,
    this.canvasRatio = 1.0,
  });

  /// Starts a session with [layout] and no images picked yet.
  factory CollageProject.empty(CollageLayout layout) {
    return CollageProject(
      layout: layout,
      imagePaths: List<String?>.filled(layout.cellCount, null),
      transforms: List<CollageCellTransform>.filled(
        layout.cellCount,
        CollageCellTransform.identity,
      ),
    );
  }

  final CollageLayout layout;

  /// One path per cell (same length/order as [layout].cells); null = empty.
  final List<String?> imagePaths;

  /// One crop/orientation transform per cell, same order as [imagePaths].
  final List<CollageCellTransform> transforms;

  /// Gap between cells in output pixels.
  final double spacing;

  /// ARGB background color shown through the spacing gaps.
  final int backgroundColor;

  /// Rounded-corner radius per cell, in output pixels.
  final double cornerRadius;

  /// Canvas width / height for the finished collage.
  final double canvasRatio;

  bool get isComplete => imagePaths.every((p) => p != null);

  CollageProject _copyWith({
    List<String?>? imagePaths,
    List<CollageCellTransform>? transforms,
    double? spacing,
    int? backgroundColor,
    double? cornerRadius,
    double? canvasRatio,
    CollageLayout? layout,
  }) {
    return CollageProject(
      layout: layout ?? this.layout,
      imagePaths: imagePaths ?? this.imagePaths,
      transforms: transforms ?? this.transforms,
      spacing: spacing ?? this.spacing,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      canvasRatio: canvasRatio ?? this.canvasRatio,
    );
  }

  CollageProject withImageAt(int index, String path) {
    final next = [...imagePaths];
    next[index] = path;
    final nextTransforms = [...transforms];
    nextTransforms[index] = CollageCellTransform.identity;
    return _copyWith(imagePaths: next, transforms: nextTransforms);
  }

  CollageProject withTransformAt(int index, CollageCellTransform transform) {
    final next = [...transforms];
    next[index] = transform;
    return _copyWith(transforms: next);
  }

  /// Swaps image + transform between two cells.
  CollageProject swapCells(int a, int b) {
    if (a == b) return this;
    final paths = [...imagePaths];
    final trans = [...transforms];
    final tmpPath = paths[a];
    paths[a] = paths[b];
    paths[b] = tmpPath;
    final tmpT = trans[a];
    trans[a] = trans[b];
    trans[b] = tmpT;
    return _copyWith(imagePaths: paths, transforms: trans);
  }

  CollageProject withSpacing(double value) =>
      _copyWith(spacing: value.clamp(0.0, 40.0));

  CollageProject withBackgroundColor(int argb) =>
      _copyWith(backgroundColor: argb);

  CollageProject withCornerRadius(double value) =>
      _copyWith(cornerRadius: value.clamp(0.0, 60.0));

  CollageProject withCanvasRatio(double ratio) => _copyWith(canvasRatio: ratio);

  CollageProject withLayout(CollageLayout newLayout) {
    // Carry over images + transforms into matching cell indices; drop/pad.
    final nextPaths = List<String?>.filled(newLayout.cellCount, null);
    final nextTransforms = List<CollageCellTransform>.filled(
      newLayout.cellCount,
      CollageCellTransform.identity,
    );
    for (var i = 0; i < nextPaths.length && i < imagePaths.length; i++) {
      nextPaths[i] = imagePaths[i];
      nextTransforms[i] = transforms[i];
    }
    return _copyWith(
      layout: newLayout,
      imagePaths: nextPaths,
      transforms: nextTransforms,
    );
  }
}
