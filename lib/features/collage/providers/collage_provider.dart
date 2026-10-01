// Riverpod state for the single active collage editing session.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/collage_layout.dart';
import '../models/collage_project.dart';

final collageProvider = NotifierProvider<CollageNotifier, CollageProject?>(
  CollageNotifier.new,
);

class CollageNotifier extends Notifier<CollageProject?> {
  @override
  CollageProject? build() => null;

  void start(CollageLayout layout) {
    state = CollageProject.empty(layout);
  }

  void clear() {
    state = null;
  }

  void setImageAt(int index, String path) {
    final current = state;
    if (current == null) return;
    state = current.withImageAt(index, path);
  }

  void setTransformAt(int index, CollageCellTransform transform) {
    final current = state;
    if (current == null) return;
    state = current.withTransformAt(index, transform);
  }

  void rotateCell(int index) {
    final current = state;
    if (current == null) return;
    final rotated = current.transforms[index].rotatedClockwise();
    state = current.withTransformAt(index, rotated);
  }

  void flipCellH(int index) {
    final current = state;
    if (current == null) return;
    final t = current.transforms[index];
    state = current.withTransformAt(index, t.copyWith(flipH: !t.flipH));
  }

  void flipCellV(int index) {
    final current = state;
    if (current == null) return;
    final t = current.transforms[index];
    state = current.withTransformAt(index, t.copyWith(flipV: !t.flipV));
  }

  void swapCells(int a, int b) {
    final current = state;
    if (current == null) return;
    state = current.swapCells(a, b);
  }

  void setLayout(CollageLayout layout) {
    final current = state;
    if (current == null) return;
    state = current.withLayout(layout);
  }

  void setSpacing(double value) {
    final current = state;
    if (current == null) return;
    state = current.withSpacing(value);
  }

  void setBackgroundColor(int argb) {
    final current = state;
    if (current == null) return;
    state = current.withBackgroundColor(argb);
  }

  void setCornerRadius(double value) {
    final current = state;
    if (current == null) return;
    state = current.withCornerRadius(value);
  }

  void setCanvasRatio(double ratio) {
    final current = state;
    if (current == null) return;
    state = current.withCanvasRatio(ratio);
  }
}
