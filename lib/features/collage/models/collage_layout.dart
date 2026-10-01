// Collage grid layout presets — each cell is a normalized (0..1) rect on
// the final canvas.

/// One cell's position within a [CollageLayout] (normalized 0..1).
class CollageCell {
  const CollageCell(this.x, this.y, this.width, this.height);

  final double x;
  final double y;
  final double width;
  final double height;
}

/// A named arrangement of [CollageCell]s.
class CollageLayout {
  const CollageLayout({
    required this.id,
    required this.label,
    required this.cells,
  });

  final String id;
  final String label;
  final List<CollageCell> cells;

  int get cellCount => cells.length;
}

/// Collage grids (InShot-style), 2…9 cells.
const kCollageLayouts = <CollageLayout>[
  CollageLayout(
    id: '2h',
    label: '2 side',
    cells: [
      CollageCell(0, 0, 0.5, 1),
      CollageCell(0.5, 0, 0.5, 1),
    ],
  ),
  CollageLayout(
    id: '2v',
    label: '2 stack',
    cells: [
      CollageCell(0, 0, 1, 0.5),
      CollageCell(0, 0.5, 1, 0.5),
    ],
  ),
  CollageLayout(
    id: '3l',
    label: '3 big-L',
    cells: [
      CollageCell(0, 0, 0.5, 1),
      CollageCell(0.5, 0, 0.5, 0.5),
      CollageCell(0.5, 0.5, 0.5, 0.5),
    ],
  ),
  CollageLayout(
    id: '3r',
    label: '3 big-R',
    cells: [
      CollageCell(0, 0, 0.5, 0.5),
      CollageCell(0, 0.5, 0.5, 0.5),
      CollageCell(0.5, 0, 0.5, 1),
    ],
  ),
  CollageLayout(
    id: '3t',
    label: '3 big-top',
    cells: [
      CollageCell(0, 0, 1, 0.5),
      CollageCell(0, 0.5, 0.5, 0.5),
      CollageCell(0.5, 0.5, 0.5, 0.5),
    ],
  ),
  CollageLayout(
    id: '3col',
    label: '3 columns',
    cells: [
      CollageCell(0, 0, 1 / 3, 1),
      CollageCell(1 / 3, 0, 1 / 3, 1),
      CollageCell(2 / 3, 0, 1 / 3, 1),
    ],
  ),
  CollageLayout(
    id: '4g',
    label: '4 grid',
    cells: [
      CollageCell(0, 0, 0.5, 0.5),
      CollageCell(0.5, 0, 0.5, 0.5),
      CollageCell(0, 0.5, 0.5, 0.5),
      CollageCell(0.5, 0.5, 0.5, 0.5),
    ],
  ),
  CollageLayout(
    id: '4col',
    label: '4 columns',
    cells: [
      CollageCell(0, 0, 0.25, 1),
      CollageCell(0.25, 0, 0.25, 1),
      CollageCell(0.5, 0, 0.25, 1),
      CollageCell(0.75, 0, 0.25, 1),
    ],
  ),
  CollageLayout(
    id: '4l',
    label: '4 big-L',
    cells: [
      CollageCell(0, 0, 0.5, 1),
      CollageCell(0.5, 0, 0.5, 1 / 3),
      CollageCell(0.5, 1 / 3, 0.5, 1 / 3),
      CollageCell(0.5, 2 / 3, 0.5, 1 / 3),
    ],
  ),
  CollageLayout(
    id: '5t',
    label: '5 — 1+4',
    cells: [
      CollageCell(0, 0, 1, 0.5),
      CollageCell(0, 0.5, 0.25, 0.5),
      CollageCell(0.25, 0.5, 0.25, 0.5),
      CollageCell(0.5, 0.5, 0.25, 0.5),
      CollageCell(0.75, 0.5, 0.25, 0.5),
    ],
  ),
  CollageLayout(
    id: '6g',
    label: '6 grid',
    cells: [
      CollageCell(0, 0, 1 / 3, 0.5),
      CollageCell(1 / 3, 0, 1 / 3, 0.5),
      CollageCell(2 / 3, 0, 1 / 3, 0.5),
      CollageCell(0, 0.5, 1 / 3, 0.5),
      CollageCell(1 / 3, 0.5, 1 / 3, 0.5),
      CollageCell(2 / 3, 0.5, 1 / 3, 0.5),
    ],
  ),
  CollageLayout(
    id: '7t',
    label: '7 — 1+6',
    cells: [
      CollageCell(0, 0, 1, 1 / 3),
      CollageCell(0, 1 / 3, 1 / 3, 1 / 3),
      CollageCell(1 / 3, 1 / 3, 1 / 3, 1 / 3),
      CollageCell(2 / 3, 1 / 3, 1 / 3, 1 / 3),
      CollageCell(0, 2 / 3, 1 / 3, 1 / 3),
      CollageCell(1 / 3, 2 / 3, 1 / 3, 1 / 3),
      CollageCell(2 / 3, 2 / 3, 1 / 3, 1 / 3),
    ],
  ),
  CollageLayout(
    id: '8g',
    label: '8 grid',
    cells: [
      CollageCell(0, 0, 0.25, 0.5),
      CollageCell(0.25, 0, 0.25, 0.5),
      CollageCell(0.5, 0, 0.25, 0.5),
      CollageCell(0.75, 0, 0.25, 0.5),
      CollageCell(0, 0.5, 0.25, 0.5),
      CollageCell(0.25, 0.5, 0.25, 0.5),
      CollageCell(0.5, 0.5, 0.25, 0.5),
      CollageCell(0.75, 0.5, 0.25, 0.5),
    ],
  ),
  CollageLayout(
    id: '9g',
    label: '9 grid',
    cells: [
      CollageCell(0, 0, 1 / 3, 1 / 3),
      CollageCell(1 / 3, 0, 1 / 3, 1 / 3),
      CollageCell(2 / 3, 0, 1 / 3, 1 / 3),
      CollageCell(0, 1 / 3, 1 / 3, 1 / 3),
      CollageCell(1 / 3, 1 / 3, 1 / 3, 1 / 3),
      CollageCell(2 / 3, 1 / 3, 1 / 3, 1 / 3),
      CollageCell(0, 2 / 3, 1 / 3, 1 / 3),
      CollageCell(1 / 3, 2 / 3, 1 / 3, 1 / 3),
      CollageCell(2 / 3, 2 / 3, 1 / 3, 1 / 3),
    ],
  ),
];

/// Canvas aspect ratio presets for the finished collage.
class CollageCanvasRatio {
  const CollageCanvasRatio(this.id, this.label, this.ratio);

  final String id;
  final String label;

  /// width / height.
  final double ratio;
}

const kCollageCanvasRatios = <CollageCanvasRatio>[
  CollageCanvasRatio('1x1', '1:1', 1.0),
  CollageCanvasRatio('9x16', '9:16', 9 / 16),
  CollageCanvasRatio('16x9', '16:9', 16 / 9),
  CollageCanvasRatio('4x5', '4:5', 4 / 5),
  CollageCanvasRatio('3x4', '3:4', 3 / 4),
];
