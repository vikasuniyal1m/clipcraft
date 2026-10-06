// Freestyle collage session — unlike the grid layout, photos here are not
// bound to fixed cells: each one is a free-floating item with its own
// position/size/rotation/stacking order on the canvas.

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

  FreestyleItem copyWith({
    double? cx,
    double? cy,
    double? sizeFraction,
    double? rotation,
    int? zIndex,
  }) {
    return FreestyleItem(
      id: id,
      imagePath: imagePath,
      cx: (cx ?? this.cx).clamp(0.0, 1.0),
      cy: (cy ?? this.cy).clamp(0.0, 1.0),
      sizeFraction: (sizeFraction ?? this.sizeFraction).clamp(0.08, 1.5),
      rotation: rotation ?? this.rotation,
      zIndex: zIndex ?? this.zIndex,
    );
  }
}

/// A single freestyle collage editing session (export-and-discard).
class FreestyleProject {
  const FreestyleProject({
    required this.items,
    this.backgroundColor = 0xFFFFFFFF,
    this.canvasRatio = 1.0,
    this.nextId = 0,
  });

  factory FreestyleProject.empty() => const FreestyleProject(items: []);

  final List<FreestyleItem> items;
  final int backgroundColor;
  final double canvasRatio;

  /// Monotonic counter used to hand out fresh [FreestyleItem.id]s.
  final int nextId;

  bool get isEmpty => items.isEmpty;

  FreestyleProject _copyWith({
    List<FreestyleItem>? items,
    int? backgroundColor,
    double? canvasRatio,
    int? nextId,
  }) {
    return FreestyleProject(
      items: items ?? this.items,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      canvasRatio: canvasRatio ?? this.canvasRatio,
      nextId: nextId ?? this.nextId,
    );
  }

  FreestyleProject withAddedImages(List<String> paths) {
    final added = <FreestyleItem>[];
    var id = nextId;
    var z = items.isEmpty ? 0 : items.map((e) => e.zIndex).reduce((a, b) => a > b ? a : b) + 1;
    // Scatter new items slightly so stacked adds are distinguishable.
    for (final path in paths) {
      final jitter = (id % 5 - 2) * 0.03;
      added.add(
        FreestyleItem(
          id: id,
          imagePath: path,
          cx: (0.5 + jitter).clamp(0.2, 0.8),
          cy: (0.5 + jitter).clamp(0.2, 0.8),
          zIndex: z,
        ),
      );
      id++;
      z++;
    }
    return _copyWith(items: [...items, ...added], nextId: id);
  }

  FreestyleProject withUpdatedItem(int id, FreestyleItem Function(FreestyleItem) update) {
    final next = [
      for (final item in items) item.id == id ? update(item) : item,
    ];
    return _copyWith(items: next);
  }

  FreestyleProject withRemovedItem(int id) {
    return _copyWith(items: items.where((e) => e.id != id).toList());
  }

  FreestyleProject withItemBroughtToFront(int id) {
    final maxZ = items.isEmpty ? 0 : items.map((e) => e.zIndex).reduce((a, b) => a > b ? a : b);
    return withUpdatedItem(id, (item) => item.copyWith(zIndex: maxZ + 1));
  }

  FreestyleProject withBackgroundColor(int argb) => _copyWith(backgroundColor: argb);

  FreestyleProject withCanvasRatio(double ratio) => _copyWith(canvasRatio: ratio);
}
