// In-memory photo editing session — base image + filter + text/sticker layers.

import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';

/// A single photo editing session (not persisted — export-and-discard).
class PhotoProject {
  const PhotoProject({
    required this.imagePath,
    this.filter = ClipFilterState.identity,
    this.textLayers = const [],
    this.stickerLayers = const [],
  });

  /// Local file path of the source image.
  final String imagePath;

  /// Color filter / adjustments applied to the whole image.
  final ClipFilterState filter;

  /// Text overlays (reuses the video editor's [TextLayer] model; timeline
  /// fields are unused for photos).
  final List<TextLayer> textLayers;

  /// Sticker/emoji overlays (reuses [StickerLayer]; timeline fields unused).
  final List<StickerLayer> stickerLayers;

  PhotoProject copyWith({
    String? imagePath,
    ClipFilterState? filter,
    List<TextLayer>? textLayers,
    List<StickerLayer>? stickerLayers,
  }) {
    return PhotoProject(
      imagePath: imagePath ?? this.imagePath,
      filter: filter ?? this.filter,
      textLayers: textLayers ?? this.textLayers,
      stickerLayers: stickerLayers ?? this.stickerLayers,
    );
  }
}
