// Riverpod state for the single active stitch-collage editing session.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/stitch_project.dart';

final stitchProvider = NotifierProvider<StitchNotifier, StitchProject?>(
  StitchNotifier.new,
);

class StitchNotifier extends Notifier<StitchProject?> {
  @override
  StitchProject? build() => null;

  void start() {
    state = StitchProject.empty();
  }

  void clear() {
    state = null;
  }

  void addImages(List<String> paths) {
    final current = state ?? StitchProject.empty();
    state = current.withAddedImages(paths);
  }

  void removeAt(int index) {
    final current = state;
    if (current == null) return;
    state = current.withRemovedAt(index);
  }

  void swap(int a, int b) {
    final current = state;
    if (current == null) return;
    state = current.withSwapped(a, b);
  }

  void setDirection(StitchDirection value) {
    final current = state;
    if (current == null) return;
    state = current.withDirection(value);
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
}
