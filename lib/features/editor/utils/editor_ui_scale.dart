import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Mild screen-relative scale so editor chrome stays consistent across phones.
///
/// Reference device ≈ 360×800 logical pixels. Clamped so tiny / tablet
/// screens don't collapse or balloon the UI.
double editorUiScale(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  final textFactor = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.25);
  final byHeight = size.height / 800.0;
  final byWidth = size.shortestSide / 360.0;
  final geometric = math.sqrt(byHeight * byWidth);
  return (geometric * (0.94 + 0.06 * textFactor)).clamp(0.82, 1.18);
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
