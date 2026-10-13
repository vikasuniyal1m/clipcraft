// Bundled Lottie (vector) sticker catalog exposed as [Sticker] records —
// same 3 animations as the photo editor's standalone picker
// (lib/features/editor/data/lottie_catalog.dart), registered here so the
// video editor's sticker panel can offer them as a normal category.

import '../models/sticker.dart';

Sticker _lottie(String id, String name, String assetPath) {
  return Sticker(
    id: 'lottie_$id',
    name: name,
    source: assetPath,
    thumbnail: assetPath,
    category: StickerCategory.lottie,
    type: StickerType.lottie,
    isAnimated: true,
  );
}

/// Lottie stickers used by the catalog.
final List<Sticker> kLottieStickers = [
  _lottie('star_spin', 'Spin Star', 'assets/lottie/star_spin.json'),
  _lottie('heart_pulse', 'Heart Pulse', 'assets/lottie/heart_pulse.json'),
  _lottie('confetti_pop', 'Confetti', 'assets/lottie/confetti_pop.json'),
];
