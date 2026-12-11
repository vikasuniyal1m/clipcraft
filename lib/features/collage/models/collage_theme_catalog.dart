// Curated collage look packs (Polaroid / Scrapbook / Y2K / Minimal).

import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/filter_catalog.dart';

/// Visual theme applied to grid (and optionally freestyle) collages.
class CollageThemeSpec {
  const CollageThemeSpec({
    required this.id,
    required this.name,
    required this.backgroundColor,
    this.spacing = 8,
    this.outerSpacing = 0,
    this.cornerRadius = 0,
    this.canvasRatio = 1.0,
    this.filterId = 'original',
    this.itemBorderColor,
    this.itemBorderWidth = 10,
    this.itemBorderRoundness = 0,
  });

  final String id;
  final String name;
  final int backgroundColor;
  final double spacing;
  final double outerSpacing;
  final double cornerRadius;
  final double canvasRatio;
  final String filterId;

  /// Freestyle per-item frame (null = clear border).
  final int? itemBorderColor;
  final double itemBorderWidth;
  final double itemBorderRoundness;

  ClipFilterState get filterState {
    final spec = FilterCatalog.getById(filterId);
    if (spec == null || spec.id == 'original') {
      return ClipFilterState.identity;
    }
    return ClipFilterState(
      filterId: spec.id,
      intensity: spec.defaultIntensity,
    );
  }
}

abstract final class CollageThemeCatalog {
  static const themes = <CollageThemeSpec>[
    CollageThemeSpec(
      id: 'clean',
      name: 'Clean',
      backgroundColor: 0xFFFFFFFF,
      spacing: 6,
      outerSpacing: 0,
      cornerRadius: 0,
    ),
    CollageThemeSpec(
      id: 'polaroid',
      name: 'Polaroid',
      backgroundColor: 0xFFF5F0E8,
      spacing: 10,
      outerSpacing: 28,
      cornerRadius: 2,
      canvasRatio: 1.0,
      filterId: 'softGlow',
      itemBorderColor: 0xFFFFFFFF,
      itemBorderWidth: 14,
      itemBorderRoundness: 2,
    ),
    CollageThemeSpec(
      id: 'scrapbook',
      name: 'Scrapbook',
      backgroundColor: 0xFFFDE68A,
      spacing: 14,
      outerSpacing: 18,
      cornerRadius: 12,
      filterId: 'filmGrain',
      itemBorderColor: 0xFFFFFFFF,
      itemBorderWidth: 8,
      itemBorderRoundness: 8,
    ),
    CollageThemeSpec(
      id: 'y2k',
      name: 'Y2K',
      backgroundColor: 0xFF0F172A,
      spacing: 4,
      outerSpacing: 12,
      cornerRadius: 18,
      filterId: 'tealOrange',
      itemBorderColor: 0xFF22D3EE,
      itemBorderWidth: 4,
      itemBorderRoundness: 16,
    ),
    CollageThemeSpec(
      id: 'minimal',
      name: 'Minimal',
      backgroundColor: 0xFFF8FAFC,
      spacing: 2,
      outerSpacing: 4,
      cornerRadius: 0,
      filterId: 'productClean',
    ),
  ];

  static CollageThemeSpec? byId(String id) {
    for (final t in themes) {
      if (t.id == id) return t;
    }
    return null;
  }
}
