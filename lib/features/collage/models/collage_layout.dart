// Collage grid layout presets — each cell is a normalized (0..1) rect on
// the final canvas.

import 'dart:math' as math;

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

/// Collage grids (InShot-style): hand-designed variants for 2…9 cells,
/// plus an auto-generated uniform grid for 10…20 (see [_evenGridLayout]).
/// Not `const` — the 10…20 entries are built by a runtime loop.
final kCollageLayouts = <CollageLayout>[
  const CollageLayout(
    id: '2h',
    label: '2 side',
    cells: [CollageCell(0, 0, 0.5, 1), CollageCell(0.5, 0, 0.5, 1)],
  ),
  const CollageLayout(
    id: '2v',
    label: '2 stack',
    cells: [CollageCell(0, 0, 1, 0.5), CollageCell(0, 0.5, 1, 0.5)],
  ),
  const CollageLayout(
    id: '2hu',
    label: '2 big-L',
    cells: [CollageCell(0, 0, 0.65, 1), CollageCell(0.65, 0, 0.35, 1)],
  ),
  const CollageLayout(
    id: '2vu',
    label: '2 big-top',
    cells: [CollageCell(0, 0, 1, 0.65), CollageCell(0, 0.65, 1, 0.35)],
  ),
  const CollageLayout(
    id: '2hu2',
    label: '2 big-R',
    cells: [CollageCell(0, 0, 0.35, 1), CollageCell(0.35, 0, 0.65, 1)],
  ),
  const CollageLayout(
    id: '2vu2',
    label: '2 big-bottom',
    cells: [CollageCell(0, 0, 1, 0.35), CollageCell(0, 0.35, 1, 0.65)],
  ),
  const CollageLayout(
    id: '3l',
    label: '3 big-L',
    cells: [
      CollageCell(0, 0, 0.5, 1),
      CollageCell(0.5, 0, 0.5, 0.5),
      CollageCell(0.5, 0.5, 0.5, 0.5),
    ],
  ),
  const CollageLayout(
    id: '3r',
    label: '3 big-R',
    cells: [
      CollageCell(0, 0, 0.5, 0.5),
      CollageCell(0, 0.5, 0.5, 0.5),
      CollageCell(0.5, 0, 0.5, 1),
    ],
  ),
  const CollageLayout(
    id: '3t',
    label: '3 big-top',
    cells: [
      CollageCell(0, 0, 1, 0.5),
      CollageCell(0, 0.5, 0.5, 0.5),
      CollageCell(0.5, 0.5, 0.5, 0.5),
    ],
  ),
  const CollageLayout(
    id: '3col',
    label: '3 columns',
    cells: [
      CollageCell(0, 0, 1 / 3, 1),
      CollageCell(1 / 3, 0, 1 / 3, 1),
      CollageCell(2 / 3, 0, 1 / 3, 1),
    ],
  ),
  const CollageLayout(
    id: '3row',
    label: '3 rows',
    cells: [
      CollageCell(0, 0, 1, 1 / 3),
      CollageCell(0, 1 / 3, 1, 1 / 3),
      CollageCell(0, 2 / 3, 1, 1 / 3),
    ],
  ),
  const CollageLayout(
    id: '3b',
    label: '3 big-bottom',
    cells: [
      CollageCell(0, 0, 0.5, 0.5),
      CollageCell(0.5, 0, 0.5, 0.5),
      CollageCell(0, 0.5, 1, 0.5),
    ],
  ),
  const CollageLayout(
    id: '3row_u',
    label: '3 rows (big mid)',
    cells: [
      CollageCell(0, 0, 1, 0.25),
      CollageCell(0, 0.25, 1, 0.5),
      CollageCell(0, 0.75, 1, 0.25),
    ],
  ),
  const CollageLayout(
    id: '3col_u',
    label: '3 columns (big mid)',
    cells: [
      CollageCell(0, 0, 0.25, 1),
      CollageCell(0.25, 0, 0.5, 1),
      CollageCell(0.75, 0, 0.25, 1),
    ],
  ),
  const CollageLayout(
    id: '4g',
    label: '4 grid',
    cells: [
      CollageCell(0, 0, 0.5, 0.5),
      CollageCell(0.5, 0, 0.5, 0.5),
      CollageCell(0, 0.5, 0.5, 0.5),
      CollageCell(0.5, 0.5, 0.5, 0.5),
    ],
  ),
  const CollageLayout(
    id: '4col',
    label: '4 columns',
    cells: [
      CollageCell(0, 0, 0.25, 1),
      CollageCell(0.25, 0, 0.25, 1),
      CollageCell(0.5, 0, 0.25, 1),
      CollageCell(0.75, 0, 0.25, 1),
    ],
  ),
  const CollageLayout(
    id: '4l',
    label: '4 big-L',
    cells: [
      CollageCell(0, 0, 0.5, 1),
      CollageCell(0.5, 0, 0.5, 1 / 3),
      CollageCell(0.5, 1 / 3, 0.5, 1 / 3),
      CollageCell(0.5, 2 / 3, 0.5, 1 / 3),
    ],
  ),
  const CollageLayout(
    id: '4r',
    label: '4 big-R',
    cells: [
      CollageCell(0, 0, 0.5, 1 / 3),
      CollageCell(0, 1 / 3, 0.5, 1 / 3),
      CollageCell(0, 2 / 3, 0.5, 1 / 3),
      CollageCell(0.5, 0, 0.5, 1),
    ],
  ),
  const CollageLayout(
    id: '4row',
    label: '4 rows',
    cells: [
      CollageCell(0, 0, 1, 0.25),
      CollageCell(0, 0.25, 1, 0.25),
      CollageCell(0, 0.5, 1, 0.25),
      CollageCell(0, 0.75, 1, 0.25),
    ],
  ),
  const CollageLayout(
    id: '4t',
    label: '4 big-top',
    cells: [
      CollageCell(0, 0, 1, 0.5),
      CollageCell(0, 0.5, 1 / 3, 0.5),
      CollageCell(1 / 3, 0.5, 1 / 3, 0.5),
      CollageCell(2 / 3, 0.5, 1 / 3, 0.5),
    ],
  ),
  const CollageLayout(
    id: '4b',
    label: '4 big-bottom',
    cells: [
      CollageCell(0, 0, 1 / 3, 0.5),
      CollageCell(1 / 3, 0, 1 / 3, 0.5),
      CollageCell(2 / 3, 0, 1 / 3, 0.5),
      CollageCell(0, 0.5, 1, 0.5),
    ],
  ),
  const CollageLayout(
    id: '4pin',
    label: '4 pinwheel',
    cells: [
      CollageCell(0, 0, 0.6, 0.6),
      CollageCell(0.6, 0, 0.4, 0.6),
      CollageCell(0, 0.6, 0.4, 0.4),
      CollageCell(0.4, 0.6, 0.6, 0.4),
    ],
  ),
  const CollageLayout(
    id: '4pin2',
    label: '4 pinwheel-R',
    cells: [
      CollageCell(0, 0, 0.4, 0.6),
      CollageCell(0.4, 0, 0.6, 0.6),
      CollageCell(0, 0.6, 0.6, 0.4),
      CollageCell(0.6, 0.6, 0.4, 0.4),
    ],
  ),
  const CollageLayout(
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
  const CollageLayout(
    id: '5col',
    label: '5 columns',
    cells: [
      CollageCell(0, 0, 0.2, 1),
      CollageCell(0.2, 0, 0.2, 1),
      CollageCell(0.4, 0, 0.2, 1),
      CollageCell(0.6, 0, 0.2, 1),
      CollageCell(0.8, 0, 0.2, 1),
    ],
  ),
  const CollageLayout(
    id: '5b',
    label: '5 — 2+3',
    cells: [
      CollageCell(0, 0, 0.5, 0.5),
      CollageCell(0.5, 0, 0.5, 0.5),
      CollageCell(0, 0.5, 1 / 3, 0.5),
      CollageCell(1 / 3, 0.5, 1 / 3, 0.5),
      CollageCell(2 / 3, 0.5, 1 / 3, 0.5),
    ],
  ),
  const CollageLayout(
    id: '5l',
    label: '5 big-L',
    cells: [
      CollageCell(0, 0, 0.5, 1),
      CollageCell(0.5, 0, 0.25, 0.5),
      CollageCell(0.75, 0, 0.25, 0.5),
      CollageCell(0.5, 0.5, 0.25, 0.5),
      CollageCell(0.75, 0.5, 0.25, 0.5),
    ],
  ),
  const CollageLayout(
    id: '5b2',
    label: '5 — 4+1',
    cells: [
      CollageCell(0, 0, 0.25, 0.5),
      CollageCell(0.25, 0, 0.25, 0.5),
      CollageCell(0.5, 0, 0.25, 0.5),
      CollageCell(0.75, 0, 0.25, 0.5),
      CollageCell(0, 0.5, 1, 0.5),
    ],
  ),
  const CollageLayout(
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
  const CollageLayout(
    id: '6gt',
    label: '6 grid tall',
    cells: [
      CollageCell(0, 0, 0.5, 1 / 3),
      CollageCell(0.5, 0, 0.5, 1 / 3),
      CollageCell(0, 1 / 3, 0.5, 1 / 3),
      CollageCell(0.5, 1 / 3, 0.5, 1 / 3),
      CollageCell(0, 2 / 3, 0.5, 1 / 3),
      CollageCell(0.5, 2 / 3, 0.5, 1 / 3),
    ],
  ),
  const CollageLayout(
    id: '6t',
    label: '6 — 1+5',
    cells: [
      CollageCell(0, 0, 1, 0.45),
      CollageCell(0, 0.45, 0.2, 0.55),
      CollageCell(0.2, 0.45, 0.2, 0.55),
      CollageCell(0.4, 0.45, 0.2, 0.55),
      CollageCell(0.6, 0.45, 0.2, 0.55),
      CollageCell(0.8, 0.45, 0.2, 0.55),
    ],
  ),
  const CollageLayout(
    id: '6b',
    label: '6 — 5+1',
    cells: [
      CollageCell(0, 0, 0.2, 0.55),
      CollageCell(0.2, 0, 0.2, 0.55),
      CollageCell(0.4, 0, 0.2, 0.55),
      CollageCell(0.6, 0, 0.2, 0.55),
      CollageCell(0.8, 0, 0.2, 0.55),
      CollageCell(0, 0.55, 1, 0.45),
    ],
  ),
  const CollageLayout(
    id: '6col',
    label: '6 columns',
    cells: [
      CollageCell(0, 0, 1 / 6, 1),
      CollageCell(1 / 6, 0, 1 / 6, 1),
      CollageCell(2 / 6, 0, 1 / 6, 1),
      CollageCell(3 / 6, 0, 1 / 6, 1),
      CollageCell(4 / 6, 0, 1 / 6, 1),
      CollageCell(5 / 6, 0, 1 / 6, 1),
    ],
  ),
  const CollageLayout(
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
  const CollageLayout(
    id: '7l',
    label: '7 big-L',
    cells: [
      CollageCell(0, 0, 0.4, 1),
      CollageCell(0.4, 0, 0.3, 1 / 3),
      CollageCell(0.7, 0, 0.3, 1 / 3),
      CollageCell(0.4, 1 / 3, 0.3, 1 / 3),
      CollageCell(0.7, 1 / 3, 0.3, 1 / 3),
      CollageCell(0.4, 2 / 3, 0.3, 1 / 3),
      CollageCell(0.7, 2 / 3, 0.3, 1 / 3),
    ],
  ),
  const CollageLayout(
    id: '7b',
    label: '7 — 6+1',
    cells: [
      CollageCell(0, 0, 1 / 3, 1 / 3),
      CollageCell(1 / 3, 0, 1 / 3, 1 / 3),
      CollageCell(2 / 3, 0, 1 / 3, 1 / 3),
      CollageCell(0, 1 / 3, 1 / 3, 1 / 3),
      CollageCell(1 / 3, 1 / 3, 1 / 3, 1 / 3),
      CollageCell(2 / 3, 1 / 3, 1 / 3, 1 / 3),
      CollageCell(0, 2 / 3, 1, 1 / 3),
    ],
  ),
  const CollageLayout(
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
  const CollageLayout(
    id: '8gt',
    label: '8 grid tall',
    cells: [
      CollageCell(0, 0, 0.5, 0.25),
      CollageCell(0.5, 0, 0.5, 0.25),
      CollageCell(0, 0.25, 0.5, 0.25),
      CollageCell(0.5, 0.25, 0.5, 0.25),
      CollageCell(0, 0.5, 0.5, 0.25),
      CollageCell(0.5, 0.5, 0.5, 0.25),
      CollageCell(0, 0.75, 0.5, 0.25),
      CollageCell(0.5, 0.75, 0.5, 0.25),
    ],
  ),
  const CollageLayout(
    id: '8t',
    label: '8 — 1+7',
    cells: [
      CollageCell(0, 0, 1, 0.3),
      CollageCell(0, 0.3, 1 / 4, 0.35),
      CollageCell(1 / 4, 0.3, 1 / 4, 0.35),
      CollageCell(2 / 4, 0.3, 1 / 4, 0.35),
      CollageCell(3 / 4, 0.3, 1 / 4, 0.35),
      CollageCell(0, 0.65, 1 / 3, 0.35),
      CollageCell(1 / 3, 0.65, 1 / 3, 0.35),
      CollageCell(2 / 3, 0.65, 1 / 3, 0.35),
    ],
  ),
  const CollageLayout(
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
  const CollageLayout(
    id: '9l',
    label: '9 big-L',
    cells: [
      CollageCell(0, 0, 0.34, 1),
      CollageCell(0.34, 0, 0.165, 0.5),
      CollageCell(0.505, 0, 0.165, 0.5),
      CollageCell(0.67, 0, 0.165, 0.5),
      CollageCell(0.835, 0, 0.165, 0.5),
      CollageCell(0.34, 0.5, 0.165, 0.5),
      CollageCell(0.505, 0.5, 0.165, 0.5),
      CollageCell(0.67, 0.5, 0.165, 0.5),
      CollageCell(0.835, 0.5, 0.165, 0.5),
    ],
  ),
  const CollageLayout(
    id: '9t',
    label: '9 — 1+8',
    cells: [
      CollageCell(0, 0, 1, 0.3),
      CollageCell(0, 0.3, 0.25, 0.35),
      CollageCell(0.25, 0.3, 0.25, 0.35),
      CollageCell(0.5, 0.3, 0.25, 0.35),
      CollageCell(0.75, 0.3, 0.25, 0.35),
      CollageCell(0, 0.65, 0.25, 0.35),
      CollageCell(0.25, 0.65, 0.25, 0.35),
      CollageCell(0.5, 0.65, 0.25, 0.35),
      CollageCell(0.75, 0.65, 0.25, 0.35),
    ],
  ),
  // 10..20: real collage apps (InShot included) don't hand-design a unique
  // artistic template for every photo count this high — past ~9 they fall
  // back to one uniform auto-grid per count instead. [_evenGridLayout]
  // reproduces that: near-square rows/cols, with the last (partially full)
  // row's cells stretched evenly so there's never a dangling gap.
  for (var n = 10; n <= 20; n++) _evenGridLayout(n),
];

/// Single-photo full-canvas layout used when a collage is reduced to 1 photo.
const kSingleCellCollageLayout = CollageLayout(
  id: '1full',
  label: '1 full',
  cells: [CollageCell(0, 0, 1, 1)],
);

/// Returns all layouts matching [count] photos (`1` -> `[kSingleCellCollageLayout]`,
/// `2..20` -> matching presets from [kCollageLayouts], `>20` -> dynamic even grid).
List<CollageLayout> collageLayoutsForCount(int count) {
  if (count <= 1) return const [kSingleCellCollageLayout];
  final matches = kCollageLayouts
      .where((l) => l.cellCount == count)
      .toList(growable: false);
  if (matches.isNotEmpty) return matches;
  return [_evenGridLayout(count)];
}

/// Preferred default layout for [count] photos (simplest/most natural first match).
CollageLayout defaultCollageLayoutForCount(int count) =>
    collageLayoutsForCount(count).first;

/// Looks up a layout by [id], including [kSingleCellCollageLayout].
CollageLayout findCollageLayoutById(String? id) {
  if (id == kSingleCellCollageLayout.id) return kSingleCellCollageLayout;
  return kCollageLayouts.firstWhere(
    (l) => l.id == id,
    orElse: () => kCollageLayouts.first,
  );
}

/// Builds an even, near-square grid for [n] cells — `cols = ceil(sqrt(n))`,
/// `rows = ceil(n / cols)`, uniform row height; a row with fewer than
/// `cols` cells (only ever the last one) stretches its cells to fill the
/// full width instead of leaving the row short.
CollageLayout _evenGridLayout(int n) {
  final cols = math.sqrt(n).ceil();
  final rows = (n / cols).ceil();
  final cellHeight = 1 / rows;
  final cells = <CollageCell>[];
  var remaining = n;
  for (var row = 0; row < rows; row++) {
    final colsInRow = math.min(cols, remaining);
    final cellWidth = 1 / colsInRow;
    for (var col = 0; col < colsInRow; col++) {
      cells.add(
        CollageCell(col * cellWidth, row * cellHeight, cellWidth, cellHeight),
      );
    }
    remaining -= colsInRow;
  }
  return CollageLayout(id: '${n}g', label: '$n grid', cells: cells);
}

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
