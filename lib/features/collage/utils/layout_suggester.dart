// Suggests the best-fitting grid layout (among layouts with the SAME cell
// count already on the canvas) for the photos actually placed — scores
// each candidate by how closely each cell's own aspect ratio matches the
// photo sitting in it, so landscape photos land in wide cells and
// portraits in tall ones instead of always needing a manual swap. Pure
// heuristic, no ML model.

import 'dart:math' as math;

import '../models/collage_layout.dart';

/// Picks the layout from [candidates] whose cells best match
/// [photoAspects] (same index as the project's `imagePaths`; null entries
/// are empty cells and skipped). Returns null if there's nothing to score
/// (no candidates, or no photos placed yet).
CollageLayout? suggestBestLayout({
  required List<CollageLayout> candidates,
  required List<double?> photoAspects,
  required double canvasRatio,
  List<int?>? subjectCounts,
}) {
  if (candidates.isEmpty) return null;

  CollageLayout? best;
  var bestScore = double.infinity;
  for (final layout in candidates) {
    var score = 0.0;
    var scored = false;
    for (var i = 0; i < layout.cells.length && i < photoAspects.length; i++) {
      final photoAspect = photoAspects[i];
      if (photoAspect == null || photoAspect <= 0) continue;
      final cell = layout.cells[i];
      if (cell.height <= 0) continue;
      final cellAspect = (cell.width / cell.height) * canvasRatio;
      if (cellAspect <= 0) continue;
      // log-ratio distance: symmetric regardless of which aspect is
      // larger, and 0 only for an exact match.
      score += (math.log(cellAspect / photoAspect)).abs();
      scored = true;

      // Photos with more detected subjects deserve more cell area —
      // penalize a crowded photo landing in a small cell.
      final count = subjectCounts != null && i < subjectCounts.length
          ? subjectCounts[i]
          : null;
      if (count != null && count > 1) {
        final cellArea = cell.width * cell.height;
        score += (count - 1) * (1 - cellArea).clamp(0, 1) * 0.5;
      }
    }
    if (!scored) continue;
    if (score < bestScore) {
      bestScore = score;
      best = layout;
    }
  }
  return best;
}
