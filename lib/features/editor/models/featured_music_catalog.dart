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
    this.isPro = false,
  });

  final String id;
  final String title;
  final int durationMs;
  final String tag;
  final int accent;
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

  static const songs = <FeaturedMusicSong>[
    FeaturedMusicSong(
      id: 's1',
      title: 'Sunshine And Lollipops',
      durationMs: 141000,
      tag: 'Ambient',
      accent: 0xFFA78BFA,
    ),
    FeaturedMusicSong(
      id: 's2',
      title: 'Take The Ball And Run',
      durationMs: 140000,
      tag: 'Trailer',
      accent: 0xFF60A5FA,
    ),
    FeaturedMusicSong(
      id: 's3',
      title: 'Corridors',
      durationMs: 41000,
      tag: 'Hip-Hop',
      accent: 0xFFF472B6,
    ),
    FeaturedMusicSong(
      id: 's4',
      title: 'Heart Beats',
      durationMs: 34000,
      tag: 'Electronic',
      accent: 0xFF34D399,
      isPro: true,
    ),
    FeaturedMusicSong(
      id: 's5',
      title: 'Game Time',
      durationMs: 84000,
      tag: 'Trailer',
      accent: 0xFFFB923C,
    ),
    FeaturedMusicSong(
      id: 's6',
      title: 'Shock The World',
      durationMs: 20000,
      tag: 'Cinematic',
      accent: 0xFF818CF8,
    ),
  ];
}
