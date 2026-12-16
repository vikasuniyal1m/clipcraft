// Riverpod state for the single active stitch-collage editing session.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/collage_project.dart' show CollageCellTransform;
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

  /// Full reordering — e.g. from the drag-and-drop reorder tray.
  void reorder(List<int> newOrder) {
    final current = state;
    if (current == null) return;
    state = current.withReordered(newOrder);
  }

  void replaceAt(int index, String path) {
    final current = state;
    if (current == null) return;
    state = current.withReplacedAt(index, path);
  }

  void setTransformAt(int index, CollageCellTransform transform) {
    final current = state;
    if (current == null) return;
    state = current.withTransformAt(index, transform);
  }

  void setFilterAt(int index, String? filterId) {
    final current = state;
    if (current == null) return;
    state = current.withFilterAt(index, filterId);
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

  void setOuterMargin(double value) {
    final current = state;
    if (current == null) return;
    state = current.withOuterMargin(value);
  }

  void setBackgroundColor(int argb) {
    final current = state;
    if (current == null) return;
    state = current.withBackgroundColor(argb);
  }

  void setBackgroundMode(StitchBackgroundMode mode) {
    final current = state;
    if (current == null) return;
    state = current.withBackgroundMode(mode);
  }

  void setGradientColors(int start, int end) {
    final current = state;
    if (current == null) return;
    state = current.withGradientColors(start, end);
  }

  void setBlendPreset(StitchBlendPreset preset) {
    final current = state;
    if (current == null) return;
    state = current.withBlendPreset(preset);
  }

  void setBlendIntensity(double value) {
    final current = state;
    if (current == null) return;
    state = current.withBlendPreset(current.blendPreset, intensity: value);
  }
}
