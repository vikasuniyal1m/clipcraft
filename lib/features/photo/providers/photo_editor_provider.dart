// Riverpod state for the single active photo editing session.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../models/photo_project.dart';

/// Holds the in-progress [PhotoProject], or null before an image is picked.
final photoEditorProvider =
    NotifierProvider<PhotoEditorNotifier, PhotoProject?>(
  PhotoEditorNotifier.new,
);

class PhotoEditorNotifier extends Notifier<PhotoProject?> {
  @override
  PhotoProject? build() => null;

  /// Starts a fresh session with the picked image.
  void start(String imagePath) {
    state = PhotoProject(imagePath: imagePath);
  }

  /// Clears the session (call after export or when leaving the editor).
  void clear() {
    state = null;
  }

  void updateFilter(ClipFilterState filter) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(filter: filter);
  }

  void addText(TextLayer layer) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(textLayers: [...current.textLayers, layer]);
  }

  void updateText(TextLayer layer) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(
      textLayers: [
        for (final existing in current.textLayers)
          if (existing.id == layer.id) layer else existing,
      ],
    );
  }

  void removeText(String id) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(
      textLayers:
          current.textLayers.where((layer) => layer.id != id).toList(),
    );
  }

  void addSticker(StickerLayer layer) {
    final current = state;
    if (current == null) return;
    state =
        current.copyWith(stickerLayers: [...current.stickerLayers, layer]);
  }

  void updateSticker(StickerLayer layer) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(
      stickerLayers: [
        for (final existing in current.stickerLayers)
          if (existing.id == layer.id) layer else existing,
      ],
    );
  }

  void removeSticker(String id) {
    final current = state;
    if (current == null) return;
    state = current.copyWith(
      stickerLayers:
          current.stickerLayers.where((layer) => layer.id != id).toList(),
    );
  }
}
