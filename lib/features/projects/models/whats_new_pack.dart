// What's New promo packs — real image/GIF stickers (InShot-style), not emoji text.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../data/gif_catalog.dart';
import '../data/lottie_sticker_catalog.dart';
import 'sticker.dart';

/// Identifies a What's New promo pack on the editor home.
enum WhatsNewPackId {
  /// Blue illustrated sticker pack (InShot BLUEMOJI-style).
  blueEmoji,

  /// Sweet dessert illustrated sticker pack.
  sweetCookies,

  /// New & featured image + GIF + Lottie stickers.
  newFeatured,
}

/// Twemoji PNG CDN — real downloadable sticker images (not unicode text).
String twemojiPngUrl(String emoji) {
  final codes = emoji.runes
      .where((r) => r != 0xFE0F) // drop variation selector
      .map((r) => r.toRadixString(16))
      .join('-');
  return 'https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/72x72/$codes.png';
}

/// Curated What's New pack shown from home promo cards.
class WhatsNewPack {
  /// Creates a pack definition.
  const WhatsNewPack({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.heroImageUrl,
    required this.accentGradient,
    required this.previewGlyphs,
    required this.stickers,
    this.badge,
  });

  /// Stable pack id.
  final WhatsNewPackId id;

  /// Display title (e.g. BLUEMOJI).
  final String title;

  /// Short pitch under the hero.
  final String subtitle;

  /// Hero / card background image.
  final String heroImageUrl;

  /// Accent gradient for chrome and empty states.
  final List<Color> accentGradient;

  /// Large glyphs shown on the home card overlay.
  final List<String> previewGlyphs;

  /// Real stickers in this pack (image / gif / lottie).
  final List<Sticker> stickers;

  /// Optional badge (e.g. New).
  final String? badge;

  /// Pack matching a home promo card, or null.
  static WhatsNewPack? forCard(EditorHomeWhatsNewCard card) {
    return WhatsNewCatalog.byPackKey(card.packId);
  }
}

/// Static catalog for What's New packs (image stickers).
abstract final class WhatsNewCatalog {
  /// All packs in display order (home + ALL hub).
  static List<WhatsNewPack> get packs => [
        blueEmoji,
        sweetCookies,
        newFeatured,
      ];

  /// Flat list of every pack sticker (for [StickerRepository] lookup).
  static List<Sticker> get allStickers {
    final seen = <String>{};
    final out = <Sticker>[];
    for (final pack in packs) {
      for (final s in pack.stickers) {
        if (seen.add(s.id)) out.add(s);
      }
    }
    return out;
  }

  /// Lookup by id.
  static WhatsNewPack byId(WhatsNewPackId id) => switch (id) {
        WhatsNewPackId.blueEmoji => blueEmoji,
        WhatsNewPackId.sweetCookies => sweetCookies,
        WhatsNewPackId.newFeatured => newFeatured,
      };

  /// Lookup by card [packId] string key, or null.
  static WhatsNewPack? byPackKey(String? key) {
    if (key == null || key.isEmpty) return null;
    for (final id in WhatsNewPackId.values) {
      if (id.name == key) return byId(id);
    }
    return null;
  }

  static Sticker _png(
    String id,
    String name,
    String emoji, {
    StickerCategory category = StickerCategory.trending,
  }) {
    final url = twemojiPngUrl(emoji);
    return Sticker(
      id: id,
      name: name,
      source: url,
      thumbnail: url,
      category: category,
      type: StickerType.image,
      isAnimated: false,
      metadata: {'pack': true, 'glyph': emoji},
    );
  }

  /// BLUEMOJI — cool blue illustrated PNG stickers.
  static final WhatsNewPack blueEmoji = WhatsNewPack(
    id: WhatsNewPackId.blueEmoji,
    title: 'BLUEMOJI',
    subtitle: 'Illustrated blue stickers you can drop on any video.',
    heroImageUrl:
        'https://images.unsplash.com/photo-1620917659427-a086e722ee30?auto=format&fit=crop&w=900&q=80',
    accentGradient: const [Color(0xFF93C5FD), Color(0xFF6366F1)],
    previewGlyphs: const ['😎', '🥶', '💙', '✨', '🤩'],
    stickers: [
      _png('wn_blue_cool', 'Cool', '😎'),
      _png('wn_blue_cold', 'Cold', '🥶'),
      _png('wn_blue_heart', 'Blue heart', '💙'),
      _png('wn_blue_sparkle', 'Sparkles', '✨'),
      _png('wn_blue_starstruck', 'Star struck', '🤩'),
      _png('wn_blue_ice', 'Ice', '🧊'),
      _png('wn_blue_drop', 'Droplet', '💧'),
      _png('wn_blue_wave', 'Wave', '🌊'),
      _png('wn_blue_diamond', 'Diamond', '🔷'),
      _png('wn_blue_gem', 'Gem', '💎'),
      _png('wn_blue_star', 'Star', '⭐'),
      _png('wn_blue_glow', 'Glow star', '🌟'),
      _png('wn_blue_ok', 'OK', '👌'),
      _png('wn_blue_peace', 'Peace', '✌️'),
      _png('wn_blue_fire', 'Fire', '🔥'),
      _png('wn_blue_hundred', '100', '💯'),
      _png('wn_blue_cap', 'Cap', '🧢'),
      _png('wn_blue_nazar', 'Nazar', '🧿'),
      _png('wn_blue_galaxy', 'Galaxy', '🌌'),
      _png('wn_blue_rocket', 'Rocket', '🚀'),
    ],
  );

  /// SWEET COOKIES — dessert illustrated PNG stickers.
  static final WhatsNewPack sweetCookies = WhatsNewPack(
    id: WhatsNewPackId.sweetCookies,
    title: 'SWEET COOKIES',
    subtitle: 'Cookie & dessert stickers — tap one, add it to your video.',
    heroImageUrl:
        'https://images.unsplash.com/photo-1558961363-fa8fdf82db35?auto=format&fit=crop&w=900&q=80',
    accentGradient: const [Color(0xFFFBCFE8), Color(0xFFF472B6)],
    previewGlyphs: const ['🍪', '🍩', '🧁', '🍰', '🍫'],
    stickers: [
      _png('wn_sweet_cookie', 'Cookie', '🍪'),
      _png('wn_sweet_donut', 'Donut', '🍩'),
      _png('wn_sweet_cupcake', 'Cupcake', '🧁'),
      _png('wn_sweet_cake', 'Cake', '🍰'),
      _png('wn_sweet_bday', 'Birthday', '🎂'),
      _png('wn_sweet_choco', 'Chocolate', '🍫'),
      _png('wn_sweet_candy', 'Candy', '🍬'),
      _png('wn_sweet_lolly', 'Lollipop', '🍭'),
      _png('wn_sweet_custard', 'Custard', '🍮'),
      _png('wn_sweet_honey', 'Honey', '🍯'),
      _png('wn_sweet_soft', 'Soft serve', '🍦'),
      _png('wn_sweet_icecream', 'Ice cream', '🍨'),
      _png('wn_sweet_shaved', 'Shaved ice', '🍧'),
      _png('wn_sweet_pie', 'Pie', '🥧'),
      _png('wn_sweet_waffle', 'Waffle', '🧇'),
      _png('wn_sweet_pancake', 'Pancakes', '🥞'),
      _png('wn_sweet_berry', 'Strawberry', '🍓'),
      _png('wn_sweet_cherry', 'Cherries', '🍒'),
      _png('wn_sweet_boba', 'Boba', '🧋'),
      _png('wn_sweet_coffee', 'Coffee', '☕'),
    ],
  );

  /// NEW & FEATURED — PNGs + animated GIFs + Lottie.
  static final WhatsNewPack newFeatured = WhatsNewPack(
    id: WhatsNewPackId.newFeatured,
    title: 'NEW & FEATURED',
    subtitle: 'Fresh illustrated stickers, GIFs & animated Lottie.',
    heroImageUrl:
        'https://images.unsplash.com/photo-1618005182384-a83a8bd57fbe?auto=format&fit=crop&w=900&q=80',
    accentGradient: const [Color(0xFFFDBA74), Color(0xFFFB923C)],
    previewGlyphs: const ['✨', '🔥', '🎉', '❤️', '⭐'],
    badge: 'New',
    stickers: [
      _png('wn_feat_sparkle', 'Sparkles', '✨'),
      _png('wn_feat_fire', 'Fire', '🔥'),
      _png('wn_feat_party', 'Party', '🎉'),
      _png('wn_feat_heart', 'Heart', '❤️'),
      _png('wn_feat_star', 'Star', '⭐'),
      _png('wn_feat_glow', 'Glow', '🌟'),
      _png('wn_feat_confetti', 'Confetti', '🎊'),
      _png('wn_feat_crown', 'Crown', '👑'),
      _png('wn_feat_rocket', 'Rocket', '🚀'),
      _png('wn_feat_trophy', 'Trophy', '🏆'),
      _png('wn_feat_rainbow', 'Rainbow', '🌈'),
      _png('wn_feat_unicorn', 'Unicorn', '🦄'),
      // Real animated GIF stickers (same engine as editor GIF tab).
      ...kGifStickers.take(8),
      ...kLottieStickers,
    ],
  );
}
