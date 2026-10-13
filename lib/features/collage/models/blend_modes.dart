// AI Blend's own per-item "Blend" tool — a practical subset of [BlendMode]
// that actually looks like something when layering photos. Not used by
// plain Freestyle (see FreestyleItem.blendModeIndex's doc comment).

import 'dart:ui' show BlendMode;

const kAiBlendModes = <BlendMode>[
  BlendMode.srcOver, // "Normal" — no blending.
  BlendMode.multiply,
  BlendMode.screen,
  BlendMode.overlay,
  BlendMode.lighten,
  BlendMode.darken,
  BlendMode.softLight,
  BlendMode.hardLight,
  BlendMode.difference,
  BlendMode.exclusion,
];

String aiBlendModeLabel(BlendMode mode) => switch (mode) {
  BlendMode.srcOver => 'Normal',
  BlendMode.multiply => 'Multiply',
  BlendMode.screen => 'Screen',
  BlendMode.overlay => 'Overlay',
  BlendMode.lighten => 'Lighten',
  BlendMode.darken => 'Darken',
  BlendMode.softLight => 'Soft Light',
  BlendMode.hardLight => 'Hard Light',
  BlendMode.difference => 'Difference',
  BlendMode.exclusion => 'Exclusion',
  _ => mode.name,
};
