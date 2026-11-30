import 'package:flutter/material.dart';

import '../../../core/utils/adaptive_layout.dart';

/// Mild screen-relative scale for editor chrome (aligned with [AdaptiveLayout]).
double editorUiScale(BuildContext context) {
  // Keep a slightly tighter clamp than home so timeline density stays usable.
  return AdaptiveLayout.scale(context).clamp(0.88, 1.38);
}

/// Scale a design-pixel size for the current device.
double editorScaled(BuildContext context, double px) =>
    px * editorUiScale(context);

/// Screen-fraction height, optionally clamped as fractions of [available].
double editorFracHeight(
  double available,
  double fraction, {
  double minFrac = 0.0,
  double maxFrac = 1.0,
}) {
  final minH = available * minFrac;
  final maxH = available * maxFrac;
  return (available * fraction).clamp(minH, maxH);
}
