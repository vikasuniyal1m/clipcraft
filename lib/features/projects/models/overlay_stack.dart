// Shared overlay z-order for text, stickers, and PIP (back → front).

/// Overlay kinds that share one project stack.
enum OverlayKind {
  pip,
  text,
  sticker,
}

/// Layer-order operations used by overlay chrome.
enum OverlayOrderOp {
  bringToFront,
  bringForward,
  sendBackward,
  sendToBack,
}

/// Default stack matching historical draw order: PIP, then text, then stickers.
List<String> seedOverlayStack({
  List<String> pipIds = const [],
  List<String> textIds = const [],
  List<String> stickerIds = const [],
}) {
  return [...pipIds, ...textIds, ...stickerIds];
}

/// Drops unknown ids and appends new ones on top.
List<String> reconcileOverlayStack({
  required List<String> stored,
  List<String> pipIds = const [],
  List<String> textIds = const [],
  List<String> stickerIds = const [],
}) {
  final known = [...pipIds, ...textIds, ...stickerIds];
  if (known.isEmpty) return const [];
  if (stored.isEmpty) {
    return seedOverlayStack(
      pipIds: pipIds,
      textIds: textIds,
      stickerIds: stickerIds,
    );
  }
  final knownSet = known.toSet();
  final kept = stored.where(knownSet.contains).toList();
  final missing = known.where((id) => !kept.contains(id));
  return [...kept, ...missing];
}

/// Places [id] at the front of the stack (painted last).
List<String> pushOverlayToFront(List<String> stack, String id) {
  final next = [...stack]..remove(id);
  next.add(id);
  return next;
}

/// Removes [id] from the overlay stack.
List<String> removeOverlayId(List<String> stack, String id) {
  return stack.where((item) => item != id).toList();
}

/// Applies a relative or absolute z-order change for [id].
List<String> applyOverlayOrder({
  required List<String> stack,
  required String id,
  required OverlayOrderOp op,
}) {
  if (!stack.contains(id)) return List<String>.from(stack);
  final next = [...stack];
  final index = next.indexOf(id);
  switch (op) {
    case OverlayOrderOp.bringToFront:
      next.removeAt(index);
      next.add(id);
      return next;
    case OverlayOrderOp.sendToBack:
      next.removeAt(index);
      next.insert(0, id);
      return next;
    case OverlayOrderOp.bringForward:
      if (index >= next.length - 1) return next;
      next[index] = next[index + 1];
      next[index + 1] = id;
      return next;
    case OverlayOrderOp.sendBackward:
      if (index <= 0) return next;
      next[index] = next[index - 1];
      next[index - 1] = id;
      return next;
  }
}

/// Resolves which overlay kind [id] belongs to.
OverlayKind? overlayKindForId({
  required String id,
  required Set<String> pipIds,
  required Set<String> textIds,
  required Set<String> stickerIds,
}) {
  if (stickerIds.contains(id)) return OverlayKind.sticker;
  if (textIds.contains(id)) return OverlayKind.text;
  if (pipIds.contains(id)) return OverlayKind.pip;
  return null;
}
