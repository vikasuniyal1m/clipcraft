// Sound-effect catalog for Audio → Effects.

/// One SFX row in the Effects browser.
class SoundEffectItem {
  const SoundEffectItem({
    required this.id,
    required this.title,
    required this.durationMs,
    required this.category,
    required this.accent,
    required this.iconName,
  });

  final String id;
  final String title;
  final int durationMs;
  final String category;
  final int accent;

  /// Catalog key mapped to a Material icon in the Effects UI.
  final String iconName;
}

/// Static InShot-like SFX catalog (swap for packaged assets later).
abstract final class SoundEffectsCatalog {
  static const categories = <String>[
    'All',
    'Whoosh',
    'Impact',
    'Pop',
    'Nature',
  ];

  static const effects = <SoundEffectItem>[
    SoundEffectItem(
      id: 'e1',
      title: 'Air Whoosh',
      durationMs: 800,
      category: 'Whoosh',
      accent: 0xFF38BDF8,
      iconName: 'whoosh',
    ),
    SoundEffectItem(
      id: 'e2',
      title: 'Fast Sweep',
      durationMs: 600,
      category: 'Whoosh',
      accent: 0xFF818CF8,
      iconName: 'whoosh',
    ),
    SoundEffectItem(
      id: 'e3',
      title: 'Boom Hit',
      durationMs: 1200,
      category: 'Impact',
      accent: 0xFFEF4444,
      iconName: 'impact',
    ),
    SoundEffectItem(
      id: 'e4',
      title: 'Bass Drop',
      durationMs: 1500,
      category: 'Impact',
      accent: 0xFFF97316,
      iconName: 'impact',
    ),
    SoundEffectItem(
      id: 'e5',
      title: 'Bubble Pop',
      durationMs: 400,
      category: 'Pop',
      accent: 0xFFEC4899,
      iconName: 'pop',
    ),
    SoundEffectItem(
      id: 'e6',
      title: 'Click Pop',
      durationMs: 300,
      category: 'Pop',
      accent: 0xFFA78BFA,
      iconName: 'pop',
    ),
    SoundEffectItem(
      id: 'e7',
      title: 'Bird Chirp',
      durationMs: 900,
      category: 'Nature',
      accent: 0xFF22C55E,
      iconName: 'nature',
    ),
    SoundEffectItem(
      id: 'e8',
      title: 'Rain Soft',
      durationMs: 2000,
      category: 'Nature',
      accent: 0xFF14B8A6,
      iconName: 'nature',
    ),
  ];

  /// Filters by [category] (`All` = every effect) and optional title [query].
  static List<SoundEffectItem> filter({
    String category = 'All',
    String query = '',
  }) {
    final needle = query.trim().toLowerCase();
    return effects.where((effect) {
      final inCategory = category == 'All' || effect.category == category;
      if (!inCategory) return false;
      if (needle.isEmpty) return true;
      return effect.title.toLowerCase().contains(needle) ||
          effect.category.toLowerCase().contains(needle);
    }).toList(growable: false);
  }
}
