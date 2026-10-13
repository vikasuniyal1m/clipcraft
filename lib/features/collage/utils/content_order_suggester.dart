// Suggests a cell order that groups visually/content-similar photos next
// to each other (e.g. all the beach shots together, all the food shots
// together) instead of whatever order they were added in. Pure logic —
// takes each photo's already-detected ML Kit label set and does a greedy
// nearest-neighbor chain, no model inference here.

/// Jaccard similarity (intersection / union) between two label sets; 0 for
/// no overlap, 1 for identical sets. Two empty sets are treated as having
/// nothing in common (0), not as a trivial match — an empty label set
/// usually means detection failed on that photo, not that it has "no
/// content", so it shouldn't attract everything else.
double _similarity(Set<String> a, Set<String> b) {
  if (a.isEmpty || b.isEmpty) return 0;
  final intersection = a.intersection(b).length;
  final union = a.length + b.length - intersection;
  return union == 0 ? 0 : intersection / union;
}

/// Returns a permutation of `0..labelSets.length-1` that greedily chains
/// together the most-similar neighbors (nearest-neighbor heuristic — not
/// optimal, but cheap and good enough for a handful of collage cells).
/// Index `i` with a null entry in [labelSets] is an empty cell and is
/// always kept in its original position (nothing to compare), so the
/// photos already placed just get reshuffled among themselves.
List<int> computeContentOrder(List<Set<String>?> labelSets) {
  final n = labelSets.length;
  final fixedEmpty = <int>{
    for (var i = 0; i < n; i++) if (labelSets[i] == null) i,
  };
  final movable = [for (var i = 0; i < n; i++) if (!fixedEmpty.contains(i)) i];
  if (movable.length < 2) return List<int>.generate(n, (i) => i);

  final remaining = movable.toSet();
  final chain = <int>[remaining.first];
  remaining.remove(chain.first);

  while (remaining.isNotEmpty) {
    final last = chain.last;
    var best = remaining.first;
    var bestScore = -1.0;
    for (final candidate in remaining) {
      final score = _similarity(labelSets[last]!, labelSets[candidate]!);
      if (score > bestScore) {
        bestScore = score;
        best = candidate;
      }
    }
    chain.add(best);
    remaining.remove(best);
  }

  // Drop the chained order back into the movable slots, in their original
  // relative positions, so empty cells stay exactly where they were.
  final result = List<int>.generate(n, (i) => i);
  for (var i = 0; i < movable.length; i++) {
    result[movable[i]] = chain[i];
  }
  return result;
}
