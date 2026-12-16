// Sticker chosen from What's New — applied once the editor opens.

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Sticker id waiting to be placed on the next opened video project.
///
/// Set from What's New pack "Add to video", cleared after [EditorScreen]
/// calls [addStickerLayer].
final pendingStickerIdProvider = StateProvider<String?>((ref) => null);
