// Riverpod state for the single active freestyle-collage editing session.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/freestyle_project.dart';

final freestyleProvider =
    NotifierProvider<FreestyleNotifier, FreestyleProject?>(
  FreestyleNotifier.new,
);

class FreestyleNotifier extends Notifier<FreestyleProject?> {
  @override
  FreestyleProject? build() => null;

  void start() {
    state = FreestyleProject.empty();
  }

  void clear() {
    state = null;
  }

  void addImages(List<String> paths) {
    final current = state ?? FreestyleProject.empty();
    state = current.withAddedImages(paths);
  }

  void updateItemTransform(
    int id, {
    double? cx,
    double? cy,
    double? sizeFraction,
    double? rotation,
  }) {
    final current = state;
    if (current == null) return;
    state = current.withUpdatedItem(
      id,
      (item) => item.copyWith(
        cx: cx,
        cy: cy,
        sizeFraction: sizeFraction,
        rotation: rotation,
      ),
    );
  }

  void removeItem(int id) {
    final current = state;
    if (current == null) return;
    state = current.withRemovedItem(id);
  }

  void bringToFront(int id) {
    final current = state;
    if (current == null) return;
    state = current.withItemBroughtToFront(id);
  }

  void setBackgroundColor(int argb) {
    final current = state;
    if (current == null) return;
    state = current.withBackgroundColor(argb);
  }

  void setCanvasRatio(double ratio) {
    final current = state;
    if (current == null) return;
    state = current.withCanvasRatio(ratio);
  }
}
