// Canvas "Background" catalog — what fills the margins behind the photo
// when a Canvas ratio is set. Grouped like InShot: Blur / Colors / Gradient
// / Aesthetic / Pattern / Texture. Colors stays a plain swatch picker
// (see [PhotoEditorNotifier.setCanvasBackgroundColor]); everything else is
// a named preset in this catalog.

enum BackgroundKind {
  blur,
  gradientLinear,
  gradientRadial,
  patternDots,
  patternStripes,
  patternGrid,
  patternChecker,
  patternWaves,
  patternDiagonal,
  textureGrain,
  texturePaper,
  textureCanvas,
  textureMarble,
  textureNoiseSoft,
}

class BackgroundPreset {
  const BackgroundPreset({
    required this.id,
    required this.label,
    required this.kind,
    this.colorA = 0xFFFFFFFF,
    this.colorB = 0xFF000000,
    this.angleDeg = 45,
    this.blurSigma = 24,
    this.darken = 0.15,
  });

  final String id;
  final String label;
  final BackgroundKind kind;
  final int colorA;
  final int colorB;

  /// Linear gradient angle in degrees.
  final double angleDeg;

  /// Blur strength for [BackgroundKind.blur].
  final double blurSigma;

  /// Dark overlay (0..1) for [BackgroundKind.blur] — helps foreground pop.
  final double darken;
}

class BackgroundCategory {
  const BackgroundCategory({required this.label, required this.presets});

  final String label;
  final List<BackgroundPreset> presets;
}

const kBackgroundCategories = <BackgroundCategory>[
  BackgroundCategory(
    label: 'Blur',
    presets: [
      BackgroundPreset(
        id: 'blur_soft',
        label: 'Soft',
        kind: BackgroundKind.blur,
        blurSigma: 14,
        darken: 0.05,
      ),
      BackgroundPreset(
        id: 'blur_classic',
        label: 'Classic',
        kind: BackgroundKind.blur,
        blurSigma: 28,
        darken: 0.15,
      ),
      BackgroundPreset(
        id: 'blur_dark',
        label: 'Dark',
        kind: BackgroundKind.blur,
        blurSigma: 32,
        darken: 0.4,
      ),
    ],
  ),
  BackgroundCategory(
    label: 'Gradient',
    presets: [
      BackgroundPreset(
        id: 'grad_sunset',
        label: 'Sunset',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFFFF9A8B,
        colorB: 0xFFFF6A88,
        angleDeg: 45,
      ),
      BackgroundPreset(
        id: 'grad_ocean',
        label: 'Ocean',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFF2E3192,
        colorB: 0xFF1BFFFF,
        angleDeg: 60,
      ),
      BackgroundPreset(
        id: 'grad_dusk',
        label: 'Dusk',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFF0F2027,
        colorB: 0xFF2C5364,
        angleDeg: 90,
      ),
      BackgroundPreset(
        id: 'grad_candy',
        label: 'Candy',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFFFBC2EB,
        colorB: 0xFFA6C1EE,
        angleDeg: 30,
      ),
      BackgroundPreset(
        id: 'grad_fire',
        label: 'Fire',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFFF83600,
        colorB: 0xFFFE8C00,
        angleDeg: 0,
      ),
      BackgroundPreset(
        id: 'grad_forest',
        label: 'Forest',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFF134E5E,
        colorB: 0xFF71B280,
        angleDeg: 75,
      ),
      BackgroundPreset(
        id: 'grad_night',
        label: 'Night',
        kind: BackgroundKind.gradientRadial,
        colorA: 0xFF191654,
        colorB: 0xFF43C6AC,
      ),
      BackgroundPreset(
        id: 'grad_royal',
        label: 'Royal',
        kind: BackgroundKind.gradientRadial,
        colorA: 0xFF41295A,
        colorB: 0xFF2F0743,
      ),
      BackgroundPreset(
        id: 'grad_mono',
        label: 'Mono',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFF3A3A3A,
        colorB: 0xFF0A0A0A,
        angleDeg: 90,
      ),
      BackgroundPreset(
        id: 'grad_gold',
        label: 'Gold',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFFFFD700,
        colorB: 0xFFB8860B,
        angleDeg: 45,
      ),
    ],
  ),
  BackgroundCategory(
    label: 'Aesthetic',
    presets: [
      BackgroundPreset(
        id: 'aes_pastel',
        label: 'Pastel',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFFFFDEE9,
        colorB: 0xFFB5FFFC,
        angleDeg: 45,
      ),
      BackgroundPreset(
        id: 'aes_lavender',
        label: 'Lavender',
        kind: BackgroundKind.gradientRadial,
        colorA: 0xFFE0C3FC,
        colorB: 0xFF8EC5FC,
      ),
      BackgroundPreset(
        id: 'aes_peach',
        label: 'Peach',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFFFFECD2,
        colorB: 0xFFFCB69F,
        angleDeg: 30,
      ),
      BackgroundPreset(
        id: 'aes_mint',
        label: 'Mint',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFFD4FC79,
        colorB: 0xFF96E6A1,
        angleDeg: 60,
      ),
      BackgroundPreset(
        id: 'aes_neon',
        label: 'Neon',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFF00F5A0,
        colorB: 0xFF00D9F5,
        angleDeg: 20,
      ),
      BackgroundPreset(
        id: 'aes_vapor',
        label: 'Vaporwave',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFFFF61D2,
        colorB: 0xFFFE9090,
        angleDeg: 50,
      ),
      BackgroundPreset(
        id: 'aes_cream',
        label: 'Cream',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFFFFF6E5,
        colorB: 0xFFF5E6CA,
        angleDeg: 90,
      ),
      BackgroundPreset(
        id: 'aes_rose',
        label: 'Rose Gold',
        kind: BackgroundKind.gradientRadial,
        colorA: 0xFFF6D5A8,
        colorB: 0xFFE8A0A0,
      ),
      BackgroundPreset(
        id: 'aes_sky',
        label: 'Sky',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFFA1C4FD,
        colorB: 0xFFC2E9FB,
        angleDeg: 90,
      ),
      BackgroundPreset(
        id: 'aes_coffee',
        label: 'Coffee',
        kind: BackgroundKind.gradientLinear,
        colorA: 0xFF6F4E37,
        colorB: 0xFF3B2412,
        angleDeg: 45,
      ),
    ],
  ),
  BackgroundCategory(
    label: 'Pattern',
    presets: [
      BackgroundPreset(
        id: 'pat_dots',
        label: 'Dots',
        kind: BackgroundKind.patternDots,
        colorA: 0xFFF5F0E8,
        colorB: 0xFF1C1C1E,
      ),
      BackgroundPreset(
        id: 'pat_stripes',
        label: 'Stripes',
        kind: BackgroundKind.patternStripes,
        colorA: 0xFFFFFFFF,
        colorB: 0xFF38BDF8,
      ),
      BackgroundPreset(
        id: 'pat_grid',
        label: 'Grid',
        kind: BackgroundKind.patternGrid,
        colorA: 0xFF1C1C1E,
        colorB: 0xFFFFFFFF,
      ),
      BackgroundPreset(
        id: 'pat_checker',
        label: 'Checker',
        kind: BackgroundKind.patternChecker,
        colorA: 0xFFFFFFFF,
        colorB: 0xFF000000,
      ),
      BackgroundPreset(
        id: 'pat_waves',
        label: 'Waves',
        kind: BackgroundKind.patternWaves,
        colorA: 0xFF0EA5E9,
        colorB: 0xFFFFFFFF,
      ),
      BackgroundPreset(
        id: 'pat_diagonal',
        label: 'Diagonal',
        kind: BackgroundKind.patternDiagonal,
        colorA: 0xFFFBBF24,
        colorB: 0xFF1C1C1E,
      ),
      BackgroundPreset(
        id: 'pat_confetti',
        label: 'Confetti Dots',
        kind: BackgroundKind.patternDots,
        colorA: 0xFFFDF2F8,
        colorB: 0xFFE040FB,
      ),
    ],
  ),
  BackgroundCategory(
    label: 'Texture',
    presets: [
      BackgroundPreset(
        id: 'tex_grain',
        label: 'Grain',
        kind: BackgroundKind.textureGrain,
        colorA: 0xFF2B2B2B,
      ),
      BackgroundPreset(
        id: 'tex_paper',
        label: 'Paper',
        kind: BackgroundKind.texturePaper,
        colorA: 0xFFF5F0E8,
      ),
      BackgroundPreset(
        id: 'tex_canvas',
        label: 'Canvas',
        kind: BackgroundKind.textureCanvas,
        colorA: 0xFFE8E0D0,
      ),
      BackgroundPreset(
        id: 'tex_marble',
        label: 'Marble',
        kind: BackgroundKind.textureMarble,
        colorA: 0xFFF3F3F3,
        colorB: 0xFFB0B0B0,
      ),
      BackgroundPreset(
        id: 'tex_soft',
        label: 'Soft Noise',
        kind: BackgroundKind.textureNoiseSoft,
        colorA: 0xFF1C1C1E,
      ),
      BackgroundPreset(
        id: 'tex_dark_grain',
        label: 'Dark Grain',
        kind: BackgroundKind.textureGrain,
        colorA: 0xFF0A0A0A,
      ),
    ],
  ),
];

/// Extra solid swatches for the "Colors" tab (beyond the basic 8 shared with
/// Collage), giving it the same "max variety" treatment.
const kBackgroundColorSwatches = <int>[
  0xFFFFFFFF,
  0xFF000000,
  0xFF1C1C1E,
  0xFFF5F0E8,
  0xFFEF4444,
  0xFFF97316,
  0xFFFBBF24,
  0xFF34D399,
  0xFF10B981,
  0xFF38BDF8,
  0xFF3B82F6,
  0xFF6366F1,
  0xFF8B5CF6,
  0xFFE040FB,
  0xFFEC4899,
  0xFF9CA3AF,
];

BackgroundPreset? backgroundPresetById(String? id) {
  if (id == null) return null;
  for (final category in kBackgroundCategories) {
    for (final preset in category.presets) {
      if (preset.id == id) return preset;
    }
  }
  return null;
}
