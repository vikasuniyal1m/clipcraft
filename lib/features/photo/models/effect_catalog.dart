// Visual "Effect" catalog — InShot-style categories (Glitch/Vibrate/Analog/
// Split/Retro/Retro 2/Lens/Glass/Netting/Weather/Stylize/Celebrate/Distort).
// Each effect maps to one of a small set of reusable rendering techniques
// ([EffectKind]) so every named effect is a real, working look rather than
// a no-op — some are close analogues (noise, scanlines, RGB split) and a
// few (Convex/Distort) are vignette-based approximations since true mesh
// warping needs a fragment shader this app doesn't ship yet.

enum EffectKind {
  rgbSplit,
  ghost,
  noise,
  scanlines,
  vignette,
  flicker,
  splitMirror,
  grid,
  confetti,
  rain,
  lightLeak,
  warmTint,
  coolTint,
  fade,
  dateStamp,
}

class EffectDef {
  const EffectDef({
    required this.id,
    required this.label,
    required this.kind,
    this.tintColor,
    this.paramA = 1.0,
  });

  final String id;
  final String label;
  final EffectKind kind;

  /// Optional ARGB tint blended in alongside the effect (gives otherwise
  /// identical kinds — e.g. two `fade` effects — a distinct look).
  final int? tintColor;

  /// Generic per-effect tuning knob (offset scale / density scale / etc.),
  /// multiplies the user's intensity slider.
  final double paramA;
}

class EffectCategory {
  const EffectCategory({required this.label, required this.effects});

  final String label;
  final List<EffectDef> effects;
}

const kEffectCategories = <EffectCategory>[
  EffectCategory(
    label: 'Glitch',
    effects: [
      EffectDef(
        id: 'glitch_glitch',
        label: 'Glitch',
        kind: EffectKind.rgbSplit,
        paramA: 1.4,
      ),
      EffectDef(id: 'glitch_noise', label: 'Noise', kind: EffectKind.noise),
      EffectDef(id: 'glitch_tv', label: 'TV', kind: EffectKind.scanlines),
      EffectDef(id: 'glitch_rgb', label: 'RGB', kind: EffectKind.rgbSplit),
      EffectDef(
        id: 'glitch_convex',
        label: 'Convex',
        kind: EffectKind.vignette,
        paramA: 1.3,
      ),
      EffectDef(id: 'glitch_ghost', label: 'Ghost', kind: EffectKind.ghost),
      EffectDef(
        id: 'glitch_jpeg',
        label: 'JPEG',
        kind: EffectKind.noise,
        paramA: 1.6,
      ),
    ],
  ),
  EffectCategory(
    label: 'Vibrate',
    effects: [
      EffectDef(
        id: 'vibrate_strobe',
        label: 'Strobe',
        kind: EffectKind.flicker,
        paramA: 1.5,
      ),
      EffectDef(
        id: 'vibrate_flow',
        label: 'Flow',
        kind: EffectKind.rgbSplit,
        paramA: 0.8,
      ),
      EffectDef(
        id: 'vibrate_multi',
        label: 'Multi',
        kind: EffectKind.splitMirror,
        paramA: 1.3,
      ),
    ],
  ),
  EffectCategory(
    label: 'Analog',
    effects: [
      EffectDef(id: 'analog_date', label: 'Date', kind: EffectKind.dateStamp),
      EffectDef(
        id: 'analog_shorts',
        label: 'Shorts',
        kind: EffectKind.fade,
        tintColor: 0x33FF8A00,
      ),
      EffectDef(
        id: 'analog_split',
        label: 'Split',
        kind: EffectKind.splitMirror,
      ),
      EffectDef(
        id: 'analog_super8',
        label: 'Super 8',
        kind: EffectKind.scanlines,
        tintColor: 0x22FFC107,
        paramA: 0.7,
      ),
      EffectDef(
        id: 'analog_flicker',
        label: 'Flicker',
        kind: EffectKind.flicker,
      ),
      EffectDef(id: 'analog_classic', label: 'Classic', kind: EffectKind.fade),
    ],
  ),
  EffectCategory(
    label: 'Split',
    effects: [
      EffectDef(
        id: 'split_split',
        label: 'Split',
        kind: EffectKind.splitMirror,
      ),
      EffectDef(
        id: 'split_mirror',
        label: 'Mirror',
        kind: EffectKind.splitMirror,
        paramA: 0.6,
      ),
      EffectDef(
        id: 'split_triple',
        label: 'Triple',
        kind: EffectKind.splitMirror,
        paramA: 1.6,
      ),
    ],
  ),
  EffectCategory(
    label: 'Retro',
    effects: [
      EffectDef(id: 'retro_warm', label: 'Warm', kind: EffectKind.warmTint),
      EffectDef(id: 'retro_fade', label: 'Fade', kind: EffectKind.fade),
      EffectDef(
        id: 'retro_pop',
        label: 'Pop',
        kind: EffectKind.warmTint,
        tintColor: 0x33FF4081,
        paramA: 1.2,
      ),
    ],
  ),
  EffectCategory(
    label: 'Retro 2',
    effects: [
      EffectDef(
        id: 'retro2_soft',
        label: 'Soft',
        kind: EffectKind.coolTint,
        paramA: 0.8,
      ),
      EffectDef(
        id: 'retro2_deep',
        label: 'Deep',
        kind: EffectKind.coolTint,
        paramA: 1.3,
      ),
      EffectDef(
        id: 'retro2_classic',
        label: 'Classic',
        kind: EffectKind.fade,
        tintColor: 0x3300BCD4,
      ),
    ],
  ),
  EffectCategory(
    label: 'Lens',
    effects: [
      EffectDef(
        id: 'lens_blur',
        label: 'Blur',
        kind: EffectKind.vignette,
        paramA: 1.1,
      ),
      EffectDef(id: 'lens_flare', label: 'Flare', kind: EffectKind.lightLeak),
      EffectDef(
        id: 'lens_vintage',
        label: 'Vintage',
        kind: EffectKind.lightLeak,
        tintColor: 0x33FFAB40,
        paramA: 0.7,
      ),
    ],
  ),
  EffectCategory(
    label: 'Glass',
    effects: [
      EffectDef(
        id: 'glass_frost',
        label: 'Frost',
        kind: EffectKind.lightLeak,
        paramA: 0.6,
      ),
      EffectDef(
        id: 'glass_shine',
        label: 'Shine',
        kind: EffectKind.lightLeak,
        paramA: 1.3,
      ),
      EffectDef(
        id: 'glass_crystal',
        label: 'Crystal',
        kind: EffectKind.grid,
        tintColor: 0x1AFFFFFF,
      ),
    ],
  ),
  EffectCategory(
    label: 'Netting',
    effects: [
      EffectDef(id: 'netting_grid', label: 'Grid', kind: EffectKind.grid),
      EffectDef(
        id: 'netting_mesh',
        label: 'Mesh',
        kind: EffectKind.grid,
        paramA: 1.6,
      ),
      EffectDef(
        id: 'netting_weave',
        label: 'Weave',
        kind: EffectKind.grid,
        paramA: 0.6,
      ),
    ],
  ),
  EffectCategory(
    label: 'Weather',
    effects: [
      EffectDef(id: 'weather_rain', label: 'Rain', kind: EffectKind.rain),
      EffectDef(
        id: 'weather_snow',
        label: 'Snow',
        kind: EffectKind.rain,
        tintColor: 0x66FFFFFF,
        paramA: 0.6,
      ),
      EffectDef(
        id: 'weather_fog',
        label: 'Fog',
        kind: EffectKind.fade,
        tintColor: 0x33FFFFFF,
      ),
    ],
  ),
  EffectCategory(
    label: 'Stylize',
    effects: [
      EffectDef(
        id: 'stylize_pop',
        label: 'Pop',
        kind: EffectKind.warmTint,
        paramA: 1.3,
      ),
      EffectDef(
        id: 'stylize_bold',
        label: 'Bold',
        kind: EffectKind.coolTint,
        paramA: 1.3,
      ),
      EffectDef(
        id: 'stylize_dream',
        label: 'Dream',
        kind: EffectKind.lightLeak,
        tintColor: 0x33E1BEE7,
      ),
    ],
  ),
  EffectCategory(
    label: 'Celebrate',
    effects: [
      EffectDef(
        id: 'celebrate_confetti',
        label: 'Confetti',
        kind: EffectKind.confetti,
      ),
      EffectDef(
        id: 'celebrate_sparkle',
        label: 'Sparkle',
        kind: EffectKind.confetti,
        paramA: 0.6,
      ),
      EffectDef(
        id: 'celebrate_party',
        label: 'Party',
        kind: EffectKind.confetti,
        paramA: 1.5,
      ),
    ],
  ),
  EffectCategory(
    label: 'Distort',
    effects: [
      EffectDef(
        id: 'distort_fisheye',
        label: 'Fisheye',
        kind: EffectKind.vignette,
        paramA: 1.5,
      ),
      EffectDef(
        id: 'distort_wave',
        label: 'Wave',
        kind: EffectKind.rgbSplit,
        paramA: 0.5,
      ),
      EffectDef(
        id: 'distort_bulge',
        label: 'Bulge',
        kind: EffectKind.vignette,
        paramA: 0.8,
      ),
    ],
  ),
];

/// Looks up an [EffectDef] by id across all categories; null for unknown/none.
EffectDef? effectById(String? id) {
  if (id == null) return null;
  for (final category in kEffectCategories) {
    for (final effect in category.effects) {
      if (effect.id == id) return effect;
    }
  }
  return null;
}
