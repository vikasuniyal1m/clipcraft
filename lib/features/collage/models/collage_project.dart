// In-memory collage editing session — layout + one image path per cell,
// plus per-cell pan/zoom/rotate/flip, overall spacing/background/ratio, and
// a whole-collage filter/text/sticker/doodle overlay (same models/widgets
// the photo editor uses, reused as-is — see collage_editor_screen.dart).

import '../../photo/models/doodle_stroke.dart';
import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import 'collage_layout.dart';

/// Per-cell crop/orientation adjustment.
///
/// [scale] >= 1 zooms in; [panX]/[panY] shift the crop — deliberately
/// unbounded (no ±1 clamp) so dragging never hits an artificial wall, at
/// the cost of being able to pan the crop outside the image entirely (see
/// `coverFitSrcRect`). [quarterTurns] rotates in 90° steps; [flipH]/
/// [flipV] mirror the image before rotation.
class CollageCellTransform {
  const CollageCellTransform({
    this.scale = 1.0,
    this.panX = 0.0,
    this.panY = 0.0,
    this.quarterTurns = 0,
    this.flipH = false,
    this.flipV = false,
    this.userAdjusted = false,
  });

  final double scale;
  final double panX;
  final double panY;

  /// 0..3 — number of 90° clockwise turns.
  final int quarterTurns;
  final bool flipH;
  final bool flipV;

  /// True once the user manually pans, zooms, rotates, or flips this tile.
  /// Auto face-priority framing skips tiles with [userAdjusted] == true when
  /// switching layouts so manual edits are preserved until explicitly reset.
  final bool userAdjusted;

  CollageCellTransform copyWith({
    double? scale,
    double? panX,
    double? panY,
    int? quarterTurns,
    bool? flipH,
    bool? flipV,
    bool? userAdjusted,
  }) {
    return CollageCellTransform(
      scale: (scale ?? this.scale).clamp(1.0, 6.0),
      // No boundary on pan — -1..1 was the exact "crop still fully covers
      // the cell" slack, which made the drag feel like it hit a wall the
      // moment it was reached. Deliberately unclamped now so there's no
      // such stop; `coverFitSrcRect` no longer clamps it either.
      panX: panX ?? this.panX,
      panY: panY ?? this.panY,
      quarterTurns: (quarterTurns ?? this.quarterTurns) % 4,
      flipH: flipH ?? this.flipH,
      flipV: flipV ?? this.flipV,
      userAdjusted: userAdjusted ?? this.userAdjusted,
    );
  }

  CollageCellTransform rotatedClockwise() =>
      copyWith(quarterTurns: (quarterTurns + 1) % 4);

  /// Default transform before smart face-priority framing or user edits.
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
      userAdjusted: json['userAdjusted'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'scale': scale,
    'panX': panX,
    'panY': panY,
    'quarterTurns': quarterTurns,
    'flipH': flipH,
    'flipV': flipV,
    'userAdjusted': userAdjusted,
  };
}

/// A single collage editing session (not persisted — export-and-discard,
/// same pattern as [PhotoProject]).
class CollageProject {
  const CollageProject({
    required this.layout,
    required this.imagePaths,
    required this.transforms,
    List<ClipFilterState>? cellFilters,
    this.spacing = 8,
    this.outerSpacing = 0,
    this.backgroundColor = 0xFFFFFFFF,
    this.cornerRadius = 0,
    this.canvasRatio = 1.0,
    this.filter = ClipFilterState.identity,
    this.textLayers = const [],
    this.stickerLayers = const [],
    this.doodleStrokes = const [],
  }) : cellFilters = cellFilters ?? const [];

  /// Starts a session with [layout] and no images picked yet.
  factory CollageProject.empty(CollageLayout layout) {
    return CollageProject(
      layout: layout,
      imagePaths: List<String?>.filled(layout.cellCount, null),
      transforms: List<CollageCellTransform>.filled(
        layout.cellCount,
        CollageCellTransform.identity,
      ),
      cellFilters: List<ClipFilterState>.filled(
        layout.cellCount,
        ClipFilterState.identity,
      ),
    );
  }

  final CollageLayout layout;

  /// One path per cell (same length/order as [layout].cells); null = empty.
  final List<String?> imagePaths;

  /// One crop/orientation transform per cell, same order as [imagePaths].
  final List<CollageCellTransform> transforms;

  /// Optional per-cell color filter (falls back to identity).
  ///
  /// Length should match [imagePaths]; shorter lists are treated as identity
  /// for missing indices. Whole-collage [filter] still applies on top.
  final List<ClipFilterState> cellFilters;

  /// Inner border — gap BETWEEN cells, in output pixels.
  final double spacing;

  /// Outer border — margin from the canvas edge to the grid itself, in
  /// output pixels. Independent of [spacing] so the frame around the whole
  /// collage can be wider/narrower than the gaps between individual photos.
  final double outerSpacing;

  /// ARGB background color shown through the spacing gaps.
  final int backgroundColor;

  /// Rounded-corner radius per cell, in output pixels.
  final double cornerRadius;

  /// Canvas width / height for the finished collage.
  final double canvasRatio;

  /// Color filter applied to the WHOLE composited collage (same
  /// [ClipFilterState] model/panel the photo editor uses).
  final ClipFilterState filter;

  /// Text overlays drawn on top of the whole grid (reuses the video
  /// editor's [TextLayer] model, same as the photo editor; timeline fields
  /// are unused here).
  final List<TextLayer> textLayers;

  /// Sticker/emoji overlays drawn on top of the whole grid (reuses
  /// [StickerLayer], same as the photo editor).
  final List<StickerLayer> stickerLayers;

  /// Freehand doodle strokes drawn on top of the whole grid (reuses the
  /// photo editor's [DoodleStroke]/[DoodlePoint] model, eraser included).
  final List<DoodleStroke> doodleStrokes;

  bool get isComplete => imagePaths.every((p) => p != null);

  CollageProject _copyWith({
    List<String?>? imagePaths,
    List<CollageCellTransform>? transforms,
    List<ClipFilterState>? cellFilters,
    double? spacing,
    double? outerSpacing,
    int? backgroundColor,
    double? cornerRadius,
    double? canvasRatio,
    CollageLayout? layout,
    ClipFilterState? filter,
    List<TextLayer>? textLayers,
    List<StickerLayer>? stickerLayers,
    List<DoodleStroke>? doodleStrokes,
  }) {
    return CollageProject(
      layout: layout ?? this.layout,
      imagePaths: imagePaths ?? this.imagePaths,
      transforms: transforms ?? this.transforms,
      cellFilters: cellFilters ?? this.cellFilters,
      spacing: spacing ?? this.spacing,
      outerSpacing: outerSpacing ?? this.outerSpacing,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      cornerRadius: cornerRadius ?? this.cornerRadius,
      canvasRatio: canvasRatio ?? this.canvasRatio,
      filter: filter ?? this.filter,
      textLayers: textLayers ?? this.textLayers,
      stickerLayers: stickerLayers ?? this.stickerLayers,
      doodleStrokes: doodleStrokes ?? this.doodleStrokes,
    );
  }

  /// Per-cell filter at [index], or identity when missing.
  ClipFilterState cellFilterAt(int index) {
    if (index < 0 || index >= cellFilters.length) {
      return ClipFilterState.identity;
    }
    return cellFilters[index];
  }

  CollageProject withCellFilterAt(int index, ClipFilterState value) {
    if (index < 0 || index >= imagePaths.length) return this;
    final next = List<ClipFilterState>.generate(
      imagePaths.length,
      (i) => cellFilterAt(i),
    );
    next[index] = value;
    return _copyWith(cellFilters: next);
  }

  CollageProject withImageAt(int index, String path) {
    final next = [...imagePaths];
    next[index] = path;
    final nextTransforms = [...transforms];
    nextTransforms[index] = CollageCellTransform.identity;
    final nextFilters = List<ClipFilterState>.generate(
      next.length,
      (i) => cellFilterAt(i),
    );
    nextFilters[index] = ClipFilterState.identity;
    return _copyWith(
      imagePaths: next,
      transforms: nextTransforms,
      cellFilters: nextFilters,
    );
  }

  /// Removes the image at [index], compacts remaining photos (preserving their
  /// transforms and per-cell filters), and automatically switches to the
  /// natural layout for the remaining image count `N` (`1..20`) so no blank
  /// placeholder slots are left behind. When 0 photos remain, resets to a
  /// single empty slot (`kSingleCellCollageLayout`).
  CollageProject withImageRemovedAt(int index) {
    if (index < 0 || index >= imagePaths.length) return this;
    final remainingPaths = <String?>[];
    final remainingTransforms = <CollageCellTransform>[];
    final remainingFilters = <ClipFilterState>[];
    for (var i = 0; i < imagePaths.length; i++) {
      if (i == index) continue;
      final path = imagePaths[i];
      if (path == null) continue;
      remainingPaths.add(path);
      remainingTransforms.add(transforms[i]);
      remainingFilters.add(cellFilterAt(i));
    }

    if (remainingPaths.isEmpty) {
      return _copyWith(
        layout: kSingleCellCollageLayout,
        imagePaths: const [null],
        transforms: const [CollageCellTransform.identity],
        cellFilters: const [ClipFilterState.identity],
      );
    }

    final nextLayout = defaultCollageLayoutForCount(remainingPaths.length);
    return _copyWith(
      layout: nextLayout,
      imagePaths: remainingPaths,
      transforms: remainingTransforms,
      cellFilters: remainingFilters,
    );
  }

  CollageProject withTransformAt(int index, CollageCellTransform transform) {
    final next = [...transforms];
    next[index] = transform;
    return _copyWith(transforms: next);
  }

  /// Reassigns which photo sits in which cell: cell `i` gets whatever
  /// photo/transform currently sits at `newOrder[i]`. [newOrder] must be a
  /// permutation of `0..imagePaths.length-1` the same length as
  /// [imagePaths]; used by the Collage editor's "Smart Order" suggestion
  /// to group content-similar photos without touching the layout/geometry
  /// at all.
  CollageProject withReordered(List<int> newOrder) {
    if (newOrder.length != imagePaths.length) return this;
    final nextPaths = [for (final i in newOrder) imagePaths[i]];
    final nextTransforms = [for (final i in newOrder) transforms[i]];
    final nextFilters = [for (final i in newOrder) cellFilterAt(i)];
    return _copyWith(
      imagePaths: nextPaths,
      transforms: nextTransforms,
      cellFilters: nextFilters,
    );
  }

  /// Swaps image + transform between two cells.
  CollageProject swapCells(int a, int b) {
    if (a == b) return this;
    final paths = [...imagePaths];
    final trans = [...transforms];
    final filters = List<ClipFilterState>.generate(
      paths.length,
      cellFilterAt,
    );
    final tmpPath = paths[a];
    paths[a] = paths[b];
    paths[b] = tmpPath;
    final tmpT = trans[a];
    trans[a] = trans[b];
    trans[b] = tmpT;
    final tmpF = filters[a];
    filters[a] = filters[b];
    filters[b] = tmpF;
    return _copyWith(
      imagePaths: paths,
      transforms: trans,
      cellFilters: filters,
    );
  }

  /// Pulls any sticker/text overlay whose saved position lies outside
  /// its touchable bounds back into range — see the matching clamp in
  /// TransformableStickerLayer/TransformableTextLayer's onScaleEnd.
  /// Flutter only hit-tests within a RenderBox's own laid-out size, so a
  /// position left outside those bounds (saved before the clamp existed)
  /// is permanently untouchable until pulled back in — this runs that
  /// pull-back once, on resume.
  CollageProject withClampedPositions() => _copyWith(
    textLayers: [
      for (final layer in textLayers)
        layer.copyWith(x: layer.x.clamp(-1.0, 1.0), y: layer.y.clamp(-1.0, 1.0)),
    ],
    stickerLayers: [
      for (final layer in stickerLayers)
        layer.copyWith(x: layer.x.clamp(-1.0, 1.0), y: layer.y.clamp(-1.0, 1.0)),
    ],
  );

  CollageProject withSpacing(double value) =>
      _copyWith(spacing: value.clamp(0.0, 40.0));

  CollageProject withOuterSpacing(double value) =>
      _copyWith(outerSpacing: value.clamp(0.0, 80.0));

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
    final nextFilters = List<ClipFilterState>.filled(
      newLayout.cellCount,
      ClipFilterState.identity,
    );
    for (var i = 0; i < nextPaths.length && i < imagePaths.length; i++) {
      nextPaths[i] = imagePaths[i];
      nextTransforms[i] = transforms[i];
      nextFilters[i] = cellFilterAt(i);
    }
    return _copyWith(
      layout: newLayout,
      imagePaths: nextPaths,
      transforms: nextTransforms,
      cellFilters: nextFilters,
    );
  }

  CollageProject withFilter(ClipFilterState value) => _copyWith(filter: value);

  CollageProject withAddedText(TextLayer layer) =>
      _copyWith(textLayers: [...textLayers, layer]);

  CollageProject withUpdatedText(TextLayer layer) => _copyWith(
    textLayers: [
      for (final existing in textLayers)
        if (existing.id == layer.id) layer else existing,
    ],
  );

  CollageProject withRemovedText(String id) => _copyWith(
    textLayers: textLayers.where((layer) => layer.id != id).toList(),
  );

  CollageProject withAddedSticker(StickerLayer layer) =>
      _copyWith(stickerLayers: [...stickerLayers, layer]);

  CollageProject withUpdatedSticker(StickerLayer layer) => _copyWith(
    stickerLayers: [
      for (final existing in stickerLayers)
        if (existing.id == layer.id) layer else existing,
    ],
  );

  CollageProject withRemovedSticker(String id) => _copyWith(
    stickerLayers: stickerLayers.where((layer) => layer.id != id).toList(),
  );

  CollageProject withAddedDoodleStroke(DoodleStroke stroke) =>
      _copyWith(doodleStrokes: [...doodleStrokes, stroke]);

  CollageProject withAppendedToLastDoodleStroke(DoodlePoint point) {
    if (doodleStrokes.isEmpty) return this;
    final strokes = [...doodleStrokes];
    strokes[strokes.length - 1] = strokes.last.withPoint(point);
    return _copyWith(doodleStrokes: strokes);
  }

  CollageProject withoutLastDoodleStroke() {
    if (doodleStrokes.isEmpty) return this;
    final strokes = [...doodleStrokes]..removeLast();
    return _copyWith(doodleStrokes: strokes);
  }

  CollageProject withClearedDoodle() => _copyWith(doodleStrokes: const []);

  /// [layout] is stored by its unique `id` and resolved back against
  /// [kCollageLayouts] on load (every entry, including the generated
  /// 10..20 even grids, has a unique id — see collage_layout.dart).
  Map<String, dynamic> toJson() => {
    'layoutId': layout.id,
    'imagePaths': imagePaths,
    'transforms': transforms.map((t) => t.toJson()).toList(),
    'spacing': spacing,
    'outerSpacing': outerSpacing,
    'backgroundColor': backgroundColor,
    'cornerRadius': cornerRadius,
    'canvasRatio': canvasRatio,
    'filter': filter.toJson(),
    'textLayers': textLayers.map((t) => t.toJson()).toList(),
    'stickerLayers': stickerLayers.map((s) => s.toJson()).toList(),
    'doodleStrokes': doodleStrokes.map((d) => d.toJson()).toList(),
  };

  factory CollageProject.fromJson(Map<String, dynamic> json) {
    final layout = findCollageLayoutById(json['layoutId'] as String?);
    final rawTransforms = (json['transforms'] as List? ?? [])
        .map((t) => CollageCellTransform.fromJson(Map<String, dynamic>.from(t)))
        .toList();
    final rawPaths = (json['imagePaths'] as List? ?? [])
        .map((p) => p as String?)
        .toList();
    // Pad/trim to the resolved layout's cell count in case of a mismatch.
    final imagePaths = List<String?>.filled(layout.cellCount, null);
    final transforms = List<CollageCellTransform>.filled(
      layout.cellCount,
      CollageCellTransform.identity,
    );
    for (var i = 0; i < layout.cellCount; i++) {
      if (i < rawPaths.length) imagePaths[i] = rawPaths[i];
      if (i < rawTransforms.length) transforms[i] = rawTransforms[i];
    }
    return CollageProject(
      layout: layout,
      imagePaths: imagePaths,
      transforms: transforms,
      spacing: (json['spacing'] as num?)?.toDouble() ?? 8,
      outerSpacing: (json['outerSpacing'] as num?)?.toDouble() ?? 0,
      backgroundColor: json['backgroundColor'] as int? ?? 0xFFFFFFFF,
      cornerRadius: (json['cornerRadius'] as num?)?.toDouble() ?? 0,
      canvasRatio: (json['canvasRatio'] as num?)?.toDouble() ?? 1.0,
      filter: ClipFilterState.fromJson(json['filter'] as Map<String, dynamic>?),
      textLayers: (json['textLayers'] as List? ?? [])
          .map((t) => TextLayer.fromJson(Map<String, dynamic>.from(t)))
          .toList(),
      stickerLayers: (json['stickerLayers'] as List? ?? [])
          .map((s) => StickerLayer.fromJson(Map<String, dynamic>.from(s)))
          .toList(),
      doodleStrokes: (json['doodleStrokes'] as List? ?? [])
          .map((d) => DoodleStroke.fromJson(Map<String, dynamic>.from(d)))
          .toList(),
    );
  }
}
