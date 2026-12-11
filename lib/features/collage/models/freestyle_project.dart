// Freestyle collage session — unlike the grid layout, photos here are not
// bound to fixed cells: each one is a free-floating item with its own
// position/size/rotation/stacking order on the canvas.

import 'dart:ui' show BlendMode;

import '../../photo/models/doodle_stroke.dart';
import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';

// BlendMode.srcOver.index — can't reference the enum member's .index in a
// const context, so this is pinned to dart:ui's documented enum order
// (clear, src, dst, srcOver, ...); guarded by
// test/features/collage/freestyle_blend_mode_test.dart.
const _kNormalBlendModeIndex = 3;

/// One photo placed freely on the freestyle canvas.
class FreestyleItem {
  const FreestyleItem({
    required this.id,
    required this.imagePath,
    required this.cx,
    required this.cy,
    this.sizeFraction = 0.45,
    this.rotation = 0.0,
    required this.zIndex,
    this.flipH = false,
    this.flipV = false,
    this.borderColor,
    this.borderWidth = 10.0,
    this.borderRoundness = 0.0,
    this.outlineColor,
    this.outlineWidth = 10.0,
    this.cropEnabled = false,
    this.cropZoom = 1.0,
    this.cropPanX = 0.0,
    this.cropPanY = 0.0,
    this.cropAspect,
    this.eraseStrokes = const [],
    this.eraseFeather = 0.0,
    this.opacity = 1.0,
    this.blendModeIndex = _kNormalBlendModeIndex,
    this.edgeFeather = 0.0,
  });

  /// Stable identity for this item within a session (not persisted).
  final int id;

  final String imagePath;

  /// Center position, normalized 0..1 against the canvas width/height.
  final double cx;
  final double cy;

  /// Item's longer on-screen edge as a fraction of the canvas's shorter
  /// side; the image keeps its natural aspect ratio inside that box.
  final double sizeFraction;

  /// Rotation in radians.
  final double rotation;

  /// Paint order — higher draws on top.
  final int zIndex;

  final bool flipH;
  final bool flipV;

  /// Frame drawn around the item — null means no border. Independent of
  /// [outlineColor] so both can be on at once (border outside, outline
  /// hugging the image edge).
  final int? borderColor;
  final double borderWidth;

  /// Corner roundness (0..60, output px) — InShot's Border panel has two
  /// sliders (width + roundness); this is the second one.
  final double borderRoundness;

  /// Outline drawn hugging the image edge — null means no outline. Has its
  /// own color/width (matching InShot's Outline panel: color swatches +
  /// width slider + preset style gallery), not just an on/off toggle.
  final int? outlineColor;
  final double outlineWidth;

  /// Crop tool: when enabled, the image fills its square box edge-to-edge
  /// (cover-fit) instead of showing the whole photo (contain-fit), using
  /// the same cover-fit-crop math as the grid collage's cells (see
  /// `coverFitSrcRect` in collage_exporter.dart, reused by both the
  /// freestyle renderer and exporter). [cropZoom]/[cropPanX]/[cropPanY]
  /// adjust that crop; pan is deliberately unbounded, same "no boundation"
  /// rule as everywhere else.
  final bool cropEnabled;
  final double cropZoom;
  final double cropPanX;
  final double cropPanY;

  /// Crop's target width/height ratio — null means "free" (the item's
  /// current box shape, usually a square). Set by tapping a ratio preset
  /// in the real InShot-style Crop tool (Free/Original/1:1/4:5/9:16/…),
  /// which reshapes the item's own bounding box to that ratio instead of
  /// just panning/zooming inside a fixed square — matching InShot's actual
  /// crop screen (a resizable rectangle + ratio presets), not a crop
  /// confined to a square.
  final double? cropAspect;

  /// Cutout tool — manual background removal, same mechanism as the photo
  /// editor's doodle eraser (`BlendMode.clear` inside a `saveLayer`), just
  /// applied to the item's own photo instead of to a separate ink layer.
  /// Points are normalized 0..1 against the item's own box (not the
  /// canvas), so the erased shape scales/moves correctly with the item —
  /// no ML/background-removal dependency involved, matching what InShot's
  /// own "Cutout" tool actually does (confirmed from reference
  /// screenshots: it's a manual eraser, not AI segmentation).
  final List<DoodleStroke> eraseStrokes;

  /// Softens the cutout eraser's edges (0..20, output px blur sigma) —
  /// the "feathering" half of the spec's "Mask / Crop Tool"; the eraser
  /// strokes themselves are the geometric-masking half.
  final double eraseFeather;

  /// AI Blend's own per-item controls (unused — stays at the defaults — in
  /// plain Freestyle): how this item's photo composites against whatever
  /// is painted beneath it (earlier/lower items, or the canvas). Index
  /// into [BlendMode.values]; default is [BlendMode.srcOver] ("Normal").
  final double opacity;
  final int blendModeIndex;
  BlendMode get blendMode => BlendMode.values[blendModeIndex];

  /// Softens the item's outer edges for AI Blend seamless look (0..24 px).
  final double edgeFeather;

  FreestyleItem copyWith({
    String? imagePath,
    double? cx,
    double? cy,
    double? sizeFraction,
    double? rotation,
    int? zIndex,
    bool? flipH,
    bool? flipV,
    bool clearBorder = false,
    int? borderColor,
    double? borderWidth,
    double? borderRoundness,
    bool clearOutline = false,
    int? outlineColor,
    double? outlineWidth,
    bool? cropEnabled,
    double? cropZoom,
    double? cropPanX,
    double? cropPanY,
    bool clearCropAspect = false,
    double? cropAspect,
    List<DoodleStroke>? eraseStrokes,
    double? eraseFeather,
    double? opacity,
    int? blendModeIndex,
    double? edgeFeather,
  }) {
    return FreestyleItem(
      id: id,
      imagePath: imagePath ?? this.imagePath,
      // No ±0..1 clamp — same "no boundation" rule as every other canvas
      // item in this app; an item can be dragged partially (or fully) off
      // the visible canvas, matching the spec's free-drag requirement.
      cx: cx ?? this.cx,
      cy: cy ?? this.cy,
      sizeFraction: (sizeFraction ?? this.sizeFraction).clamp(0.08, 2.5),
      rotation: rotation ?? this.rotation,
      zIndex: zIndex ?? this.zIndex,
      flipH: flipH ?? this.flipH,
      flipV: flipV ?? this.flipV,
      borderColor: clearBorder ? null : (borderColor ?? this.borderColor),
      borderWidth: borderWidth ?? this.borderWidth,
      borderRoundness: (borderRoundness ?? this.borderRoundness).clamp(
        0.0,
        60.0,
      ),
      outlineColor: clearOutline ? null : (outlineColor ?? this.outlineColor),
      outlineWidth: outlineWidth ?? this.outlineWidth,
      cropEnabled: cropEnabled ?? this.cropEnabled,
      cropZoom: (cropZoom ?? this.cropZoom).clamp(1.0, 6.0),
      cropPanX: cropPanX ?? this.cropPanX,
      cropPanY: cropPanY ?? this.cropPanY,
      cropAspect: clearCropAspect ? null : (cropAspect ?? this.cropAspect),
      eraseStrokes: eraseStrokes ?? this.eraseStrokes,
      eraseFeather: (eraseFeather ?? this.eraseFeather).clamp(0.0, 20.0),
      opacity: (opacity ?? this.opacity).clamp(0.0, 1.0),
      blendModeIndex: blendModeIndex ?? this.blendModeIndex,
      edgeFeather: (edgeFeather ?? this.edgeFeather).clamp(0.0, 24.0),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'imagePath': imagePath,
    'cx': cx,
    'cy': cy,
    'sizeFraction': sizeFraction,
    'rotation': rotation,
    'zIndex': zIndex,
    'flipH': flipH,
    'flipV': flipV,
    'borderColor': borderColor,
    'borderWidth': borderWidth,
    'borderRoundness': borderRoundness,
    'outlineColor': outlineColor,
    'outlineWidth': outlineWidth,
    'cropEnabled': cropEnabled,
    'cropZoom': cropZoom,
    'cropPanX': cropPanX,
    'cropPanY': cropPanY,
    'cropAspect': cropAspect,
    'eraseStrokes': eraseStrokes.map((s) => s.toJson()).toList(),
    'eraseFeather': eraseFeather,
    'opacity': opacity,
    'blendModeIndex': blendModeIndex,
    'edgeFeather': edgeFeather,
  };

  factory FreestyleItem.fromJson(Map<String, dynamic> json) => FreestyleItem(
    id: json['id'] as int,
    imagePath: json['imagePath'] as String,
    cx: (json['cx'] as num).toDouble(),
    cy: (json['cy'] as num).toDouble(),
    sizeFraction: (json['sizeFraction'] as num?)?.toDouble() ?? 0.45,
    rotation: (json['rotation'] as num?)?.toDouble() ?? 0.0,
    zIndex: json['zIndex'] as int? ?? 0,
    flipH: json['flipH'] as bool? ?? false,
    flipV: json['flipV'] as bool? ?? false,
    borderColor: json['borderColor'] as int?,
    borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 10.0,
    borderRoundness: (json['borderRoundness'] as num?)?.toDouble() ?? 0.0,
    outlineColor: json['outlineColor'] as int?,
    outlineWidth: (json['outlineWidth'] as num?)?.toDouble() ?? 10.0,
    cropEnabled: json['cropEnabled'] as bool? ?? false,
    cropZoom: (json['cropZoom'] as num?)?.toDouble() ?? 1.0,
    cropPanX: (json['cropPanX'] as num?)?.toDouble() ?? 0.0,
    cropPanY: (json['cropPanY'] as num?)?.toDouble() ?? 0.0,
    cropAspect: (json['cropAspect'] as num?)?.toDouble(),
    eraseStrokes: (json['eraseStrokes'] as List? ?? [])
        .map((s) => DoodleStroke.fromJson(Map<String, dynamic>.from(s)))
        .toList(),
    eraseFeather: (json['eraseFeather'] as num?)?.toDouble() ?? 0.0,
    opacity: (json['opacity'] as num?)?.toDouble() ?? 1.0,
    blendModeIndex: json['blendModeIndex'] as int? ?? _kNormalBlendModeIndex,
    edgeFeather: (json['edgeFeather'] as num?)?.toDouble() ?? 0.0,
  );
}

/// A single freestyle collage editing session (export-and-discard).
class FreestyleProject {
  const FreestyleProject({
    required this.items,
    this.backgroundColor = 0xFFFFFFFF,
    this.canvasRatio = 1.0,
    this.nextId = 0,
    this.borderColor,
    this.borderWidth = 10.0,
    this.filter = ClipFilterState.identity,
    this.textLayers = const [],
    this.stickerLayers = const [],
    this.doodleStrokes = const [],
    this.backgroundImagePath,
  });

  factory FreestyleProject.empty() => const FreestyleProject(items: []);

  /// AI Blend only (stays null in plain Freestyle) — the locked BASE photo
  /// the blend overlays composite onto. Unlike every [FreestyleItem], it
  /// isn't draggable/resizable/rotatable and isn't part of [items]: it's
  /// the canvas's own backdrop, filling it edge-to-edge (cover-fit),
  /// exactly the "Background + Overlay(s)" shape real blend tools use —
  /// not just another floating photo.
  final String? backgroundImagePath;

  final List<FreestyleItem> items;
  final int backgroundColor;
  final double canvasRatio;

  /// Monotonic counter used to hand out fresh [FreestyleItem.id]s.
  final int nextId;

  /// Whole-canvas frame — InShot's canvas-level "Border" tool (separate
  /// from each item's own per-item border).
  final int? borderColor;
  final double borderWidth;

  /// Color filter applied to the WHOLE composited canvas (same
  /// [ClipFilterState] model/panel the photo editor and grid collage use).
  final ClipFilterState filter;

  /// Text overlays drawn on top of the whole canvas (reuses [TextLayer],
  /// same as the grid collage's own whole-canvas overlay).
  final List<TextLayer> textLayers;

  /// Sticker/emoji overlays drawn on top of the whole canvas.
  final List<StickerLayer> stickerLayers;

  /// Freehand doodle strokes drawn on top of the whole canvas (eraser
  /// included — same mechanism as the grid collage's doodle overlay).
  final List<DoodleStroke> doodleStrokes;

  bool get isEmpty => items.isEmpty;

  FreestyleProject _copyWith({
    List<FreestyleItem>? items,
    int? backgroundColor,
    double? canvasRatio,
    int? nextId,
    bool clearBorder = false,
    int? borderColor,
    double? borderWidth,
    ClipFilterState? filter,
    List<TextLayer>? textLayers,
    List<StickerLayer>? stickerLayers,
    List<DoodleStroke>? doodleStrokes,
    String? backgroundImagePath,
  }) {
    return FreestyleProject(
      items: items ?? this.items,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      canvasRatio: canvasRatio ?? this.canvasRatio,
      nextId: nextId ?? this.nextId,
      borderColor: clearBorder ? null : (borderColor ?? this.borderColor),
      borderWidth: borderWidth ?? this.borderWidth,
      filter: filter ?? this.filter,
      textLayers: textLayers ?? this.textLayers,
      stickerLayers: stickerLayers ?? this.stickerLayers,
      doodleStrokes: doodleStrokes ?? this.doodleStrokes,
      backgroundImagePath: backgroundImagePath ?? this.backgroundImagePath,
    );
  }

  /// Sets/replaces the AI Blend base photo — see [backgroundImagePath].
  FreestyleProject withBackgroundImage(String path) =>
      _copyWith(backgroundImagePath: path);

  FreestyleProject withBorder({
    bool clear = false,
    int? color,
    double? width,
  }) => _copyWith(clearBorder: clear, borderColor: color, borderWidth: width);

  FreestyleProject withFilter(ClipFilterState value) =>
      _copyWith(filter: value);

  FreestyleProject withAddedText(TextLayer layer) =>
      _copyWith(textLayers: [...textLayers, layer]);

  FreestyleProject withUpdatedText(TextLayer layer) => _copyWith(
    textLayers: [
      for (final existing in textLayers)
        if (existing.id == layer.id) layer else existing,
    ],
  );

  FreestyleProject withRemovedText(String id) => _copyWith(
    textLayers: textLayers.where((layer) => layer.id != id).toList(),
  );

  FreestyleProject withAddedSticker(StickerLayer layer) =>
      _copyWith(stickerLayers: [...stickerLayers, layer]);

  FreestyleProject withUpdatedSticker(StickerLayer layer) => _copyWith(
    stickerLayers: [
      for (final existing in stickerLayers)
        if (existing.id == layer.id) layer else existing,
    ],
  );

  FreestyleProject withRemovedSticker(String id) => _copyWith(
    stickerLayers: stickerLayers.where((layer) => layer.id != id).toList(),
  );

  FreestyleProject withAddedDoodleStroke(DoodleStroke stroke) =>
      _copyWith(doodleStrokes: [...doodleStrokes, stroke]);

  FreestyleProject withAppendedToLastDoodleStroke(DoodlePoint point) {
    if (doodleStrokes.isEmpty) return this;
    final strokes = [...doodleStrokes];
    strokes[strokes.length - 1] = strokes.last.withPoint(point);
    return _copyWith(doodleStrokes: strokes);
  }

  FreestyleProject withoutLastDoodleStroke() {
    if (doodleStrokes.isEmpty) return this;
    final strokes = [...doodleStrokes]..removeLast();
    return _copyWith(doodleStrokes: strokes);
  }

  FreestyleProject withClearedDoodle() => _copyWith(doodleStrokes: const []);

  /// Pulls any item/sticker/text layer whose saved position lies outside
  /// its touchable bounds back into range — see the matching clamps in
  /// TransformableStickerLayer/TransformableTextLayer's onScaleEnd and
  /// this item's own onChanged handler in collage_editor_screen.dart.
  /// Flutter only hit-tests within a RenderBox's own laid-out size, so a
  /// position left outside those bounds (saved before the clamp existed,
  /// or from data edited elsewhere) is permanently untouchable until
  /// pulled back in — this runs that pull-back once, on resume.
  FreestyleProject withClampedPositions() => _copyWith(
    items: [
      for (final item in items)
        item.copyWith(
          cx: item.cx.clamp(-0.49, 1.49),
          cy: item.cy.clamp(-0.49, 1.49),
        ),
    ],
    textLayers: [
      for (final layer in textLayers)
        layer.copyWith(x: layer.x.clamp(-1.0, 1.0), y: layer.y.clamp(-1.0, 1.0)),
    ],
    stickerLayers: [
      for (final layer in stickerLayers)
        layer.copyWith(x: layer.x.clamp(-1.0, 1.0), y: layer.y.clamp(-1.0, 1.0)),
    ],
  );

  /// [aspects] (width/height), parallel to [paths], seeds each new item's
  /// [FreestyleItem.cropAspect] with its actual decoded image aspect ratio
  /// — so the item's box exactly matches the image's shape with no
  /// letterboxing gap, instead of defaulting to a square box. Pass null
  /// (or a shorter/missing list) for an entry whose aspect couldn't be
  /// decoded; that item just falls back to the old square-box behavior.
  FreestyleProject withAddedImages(List<String> paths, [List<double?>? aspects]) {
    final added = <FreestyleItem>[];
    var id = nextId;
    var z = items.isEmpty
        ? 0
        : items.map((e) => e.zIndex).reduce((a, b) => a > b ? a : b) + 1;
    // Scatter new items slightly so stacked adds are distinguishable.
    for (var i = 0; i < paths.length; i++) {
      final path = paths[i];
      final jitter = (id % 5 - 2) * 0.03;
      added.add(
        FreestyleItem(
          id: id,
          imagePath: path,
          cx: (0.5 + jitter).clamp(0.2, 0.8),
          cy: (0.5 + jitter).clamp(0.2, 0.8),
          zIndex: z,
          cropAspect: (aspects != null && i < aspects.length)
              ? aspects[i]
              : null,
        ),
      );
      id++;
      z++;
    }
    return _copyWith(items: [...items, ...added], nextId: id);
  }

  FreestyleProject withUpdatedItem(
    int id,
    FreestyleItem Function(FreestyleItem) update,
  ) {
    final next = [
      for (final item in items) item.id == id ? update(item) : item,
    ];
    return _copyWith(items: next);
  }

  FreestyleProject withRemovedItem(int id) {
    return _copyWith(items: items.where((e) => e.id != id).toList());
  }

  FreestyleProject withItemBroughtToFront(int id) {
    final maxZ = items.isEmpty
        ? 0
        : items.map((e) => e.zIndex).reduce((a, b) => a > b ? a : b);
    return withUpdatedItem(id, (item) => item.copyWith(zIndex: maxZ + 1));
  }

  /// Opposite of [withItemBroughtToFront] — drops the item below every
  /// other one.
  FreestyleProject withItemSentToBack(int id) {
    final minZ = items.isEmpty
        ? 0
        : items.map((e) => e.zIndex).reduce((a, b) => a < b ? a : b);
    return withUpdatedItem(id, (item) => item.copyWith(zIndex: minZ - 1));
  }

  /// Clones an item with a fresh id, slightly offset so the copy is
  /// distinguishable from the original, placed above everything else.
  FreestyleProject withDuplicatedItem(int id) {
    final source = items.cast<FreestyleItem?>().firstWhere(
      (i) => i?.id == id,
      orElse: () => null,
    );
    if (source == null) return this;
    final maxZ = items.map((e) => e.zIndex).reduce((a, b) => a > b ? a : b);
    final clone = source.copyWith(
      cx: (source.cx + 0.05).clamp(0.0, 1.0),
      cy: (source.cy + 0.05).clamp(0.0, 1.0),
      zIndex: maxZ + 1,
    );
    final cloneWithId = FreestyleItem(
      id: nextId,
      imagePath: clone.imagePath,
      cx: clone.cx,
      cy: clone.cy,
      sizeFraction: clone.sizeFraction,
      rotation: clone.rotation,
      zIndex: clone.zIndex,
      flipH: clone.flipH,
      flipV: clone.flipV,
      borderColor: clone.borderColor,
      borderWidth: clone.borderWidth,
      borderRoundness: clone.borderRoundness,
      outlineColor: clone.outlineColor,
      outlineWidth: clone.outlineWidth,
      cropEnabled: clone.cropEnabled,
      cropZoom: clone.cropZoom,
      cropPanX: clone.cropPanX,
      cropPanY: clone.cropPanY,
      cropAspect: clone.cropAspect,
      eraseStrokes: clone.eraseStrokes,
      eraseFeather: clone.eraseFeather,
      opacity: clone.opacity,
      blendModeIndex: clone.blendModeIndex,
      edgeFeather: clone.edgeFeather,
    );
    return _copyWith(items: [...items, cloneWithId], nextId: nextId + 1);
  }

  /// Re-centers an item on the canvas — the quick "Align center" action.
  FreestyleProject withItemCentered(int id) =>
      withUpdatedItem(id, (item) => item.copyWith(cx: 0.5, cy: 0.5));

  FreestyleProject withBackgroundColor(int argb) =>
      _copyWith(backgroundColor: argb);

  FreestyleProject withCanvasRatio(double ratio) =>
      _copyWith(canvasRatio: ratio);

  Map<String, dynamic> toJson() => {
    'items': items.map((i) => i.toJson()).toList(),
    'backgroundColor': backgroundColor,
    'canvasRatio': canvasRatio,
    'nextId': nextId,
    'borderColor': borderColor,
    'borderWidth': borderWidth,
    'filter': filter.toJson(),
    'textLayers': textLayers.map((t) => t.toJson()).toList(),
    'stickerLayers': stickerLayers.map((s) => s.toJson()).toList(),
    'doodleStrokes': doodleStrokes.map((d) => d.toJson()).toList(),
    'backgroundImagePath': backgroundImagePath,
  };

  factory FreestyleProject.fromJson(Map<String, dynamic> json) =>
      FreestyleProject(
        items: (json['items'] as List? ?? [])
            .map((i) => FreestyleItem.fromJson(Map<String, dynamic>.from(i)))
            .toList(),
        backgroundColor: json['backgroundColor'] as int? ?? 0xFFFFFFFF,
        canvasRatio: (json['canvasRatio'] as num?)?.toDouble() ?? 1.0,
        nextId: json['nextId'] as int? ?? 0,
        borderColor: json['borderColor'] as int?,
        borderWidth: (json['borderWidth'] as num?)?.toDouble() ?? 10.0,
        filter: ClipFilterState.fromJson(
          json['filter'] as Map<String, dynamic>?,
        ),
        textLayers: (json['textLayers'] as List? ?? [])
            .map((t) => TextLayer.fromJson(Map<String, dynamic>.from(t)))
            .toList(),
        stickerLayers: (json['stickerLayers'] as List? ?? [])
            .map((s) => StickerLayer.fromJson(Map<String, dynamic>.from(s)))
            .toList(),
        doodleStrokes: (json['doodleStrokes'] as List? ?? [])
            .map((d) => DoodleStroke.fromJson(Map<String, dynamic>.from(d)))
            .toList(),
        backgroundImagePath: json['backgroundImagePath'] as String?,
      );
}
