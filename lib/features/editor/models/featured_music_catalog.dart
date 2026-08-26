// Featured / catalog music metadata for the InShot-style Music browser.

/// Curated album card in the Featured tab.
class MusicAlbumCard {
  const MusicAlbumCard({
    required this.id,
    required this.title,
    required this.accent,
  });

  final String id;
  final String title;
  final int accent; // ARGB
}

/// One catalog song row (Featured library).
class FeaturedMusicSong {
  const FeaturedMusicSong({
    required this.id,
    required this.title,
    required this.durationMs,
    required this.tag,
    required this.accent,
    required this.category,
    this.isPro = false,
  });

  final String id;
  final String title;
  final int durationMs;
  final String tag;
  final int accent;
  final String category;
  final bool isPro;
}

/// Static InShot-like Music catalog (swap for API later).
abstract final class FeaturedMusicCatalog {
  static const albums = <MusicAlbumCard>[
    MusicAlbumCard(id: 'a1', title: 'Power Shorts', accent: 0xFF22C55E),
    MusicAlbumCard(id: 'a2', title: 'Multi Shorts', accent: 0xFFEC4899),
    MusicAlbumCard(id: 'a3', title: 'Passion', accent: 0xFFF59E0B),
    MusicAlbumCard(id: 'a4', title: 'Daily Ease', accent: 0xFF8B5CF6),
  ];

  static const categories = <String>[
    'Hot',
    'Chill',
    'Happy',
    'Rock',
    'Romance',
    'Cinematic',
  ];

  // Durations match generated demo tones (see FeaturedMusicAudioFactory).
  static const songs = <FeaturedMusicSong>[
    FeaturedMusicSong(
      id: 's1',
      title: 'Sunshine And Lollipops',
      durationMs: 28000,
      tag: 'Ambient',
      category: 'Happy',
      accent: 0xFFA78BFA,
    ),
    FeaturedMusicSong(
      id: 's2',
      title: 'Take The Ball And Run',
      durationMs: 32000,
      tag: 'Trailer',
      category: 'Rock',
      accent: 0xFF60A5FA,
    ),
    FeaturedMusicSong(
      id: 's3',
      title: 'Corridors',
      durationMs: 22000,
      tag: 'Hip-Hop',
      category: 'Chill',
      accent: 0xFFF472B6,
    ),
    FeaturedMusicSong(
      id: 's4',
      title: 'Heart Beats',
      durationMs: 24000,
      tag: 'Electronic',
      category: 'Romance',
      accent: 0xFF34D399,
      isPro: true,
    ),
    FeaturedMusicSong(
      id: 's5',
      title: 'Game Time',
      durationMs: 30000,
      tag: 'Trailer',
      category: 'Happy',
      accent: 0xFFFB923C,
    ),
    FeaturedMusicSong(
      id: 's6',
      title: 'Shock The World',
      durationMs: 18000,
      tag: 'Cinematic',
      category: 'Cinematic',
      accent: 0xFF818CF8,
    ),
  ];

  /// Featured list filtered by [category] (`Hot` = all) and title/tag [query].
  static List<FeaturedMusicSong> filter({
    String category = 'Hot',
    String query = '',
  }) {
    final needle = query.trim().toLowerCase();
    return songs.where((song) {
      final inCategory = category == 'Hot' || song.category == category;
      if (!inCategory) return false;
      if (needle.isEmpty) return true;
      return song.title.toLowerCase().contains(needle) ||
          song.tag.toLowerCase().contains(needle) ||
          song.category.toLowerCase().contains(needle);
    }).toList(growable: false);
  }
}
