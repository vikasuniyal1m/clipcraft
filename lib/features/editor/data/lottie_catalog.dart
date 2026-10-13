// Built-in animated (Lottie) stickers bundled with the app — no network
// fetch, so they're always available offline.

class LottieStickerDef {
  const LottieStickerDef({
    required this.id,
    required this.label,
    required this.assetPath,
    required this.previewEmoji,
  });

  final String id;
  final String label;
  final String assetPath;

  /// Shown on the picker tile while the real animation loads/as a static
  /// fallback icon — cheaper than rendering a live Lottie thumbnail for
  /// every tile in a grid.
  final String previewEmoji;
}

const kLottieStickerCatalog = <LottieStickerDef>[
  LottieStickerDef(
    id: 'lottie_star_spin',
    label: 'Spin Star',
    assetPath: 'assets/lottie/star_spin.json',
    previewEmoji: '⭐',
  ),
  LottieStickerDef(
    id: 'lottie_heart_pulse',
    label: 'Heart Pulse',
    assetPath: 'assets/lottie/heart_pulse.json',
    previewEmoji: '💗',
  ),
  LottieStickerDef(
    id: 'lottie_confetti_pop',
    label: 'Confetti',
    assetPath: 'assets/lottie/confetti_pop.json',
    previewEmoji: '🎉',
  ),
];
