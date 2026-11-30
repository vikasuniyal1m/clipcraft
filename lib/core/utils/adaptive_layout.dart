// MediaQuery-driven layout scale — phone design tokens grow smoothly on tablet.

import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Shared responsive helpers. Pass phone design pixels into [s]; they scale
/// from a ~390pt reference shortest-side using [MediaQuery].
abstract final class AdaptiveLayout {
  /// Design reference (typical modern phone shortest side).
  static const double _refShortest = 390;

  static const double tabletBreakpoint = 600;
  static const double wideBreakpoint = 900;

  /// Smooth scale from phone → tablet (not a hard jump).
  static double scale(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final text = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.3);
    final byShortest = size.shortestSide / _refShortest;
    // Soften height so landscape tablets don't explode vertical chrome.
    final byHeight = (size.height / 844).clamp(0.75, 1.35);
    final geometric = math.sqrt(byShortest * byHeight);
    return (geometric * (0.96 + 0.04 * text)).clamp(0.88, 1.42);
  }

  /// Scale a phone design-pixel value for the current device.
  static double s(BuildContext context, double phonePx) =>
      phonePx * scale(context);

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).shortestSide >= tabletBreakpoint;

  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= wideBreakpoint;

  /// Page gutters from screen width.
  static double horizontalPadding(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w >= wideBreakpoint) return s(context, 40);
    if (w >= tabletBreakpoint) return s(context, 28);
    return s(context, 20);
  }

  /// Vertical rhythm between home sections.
  static double sectionGap(BuildContext context) => s(context, 28);

  /// Home / feed content max width — ~70–78% of screen on tablet.
  static double pageMaxWidth(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w < tabletBreakpoint) return w;
    return (w * (isWide(context) ? 0.70 : 0.78)).clamp(560.0, 880.0);
  }

  /// Editor dock / toolbar max width — wider than home, still not edge-to-edge.
  static double editorChromeMaxWidth(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w < tabletBreakpoint) return w;
    return (w * 0.90).clamp(640.0, 1120.0);
  }

  /// CREATE card max width so action circles stay grouped.
  static double createCardMaxWidth(BuildContext context) {
    if (!isTablet(context)) return double.infinity;
    return s(context, 420);
  }

  /// Recent-project card width.
  static double recentCardWidth(BuildContext context) => s(context, 148);

  /// Recent-project strip height.
  static double recentStripHeight(BuildContext context) => s(context, 132);

  /// Editor tool tile footprint.
  static double toolTileWidth(BuildContext context) => s(context, 68);

  static EdgeInsets pageInsets(BuildContext context) =>
      EdgeInsets.symmetric(horizontal: horizontalPadding(context));

  /// Centers [child] with dynamic max width + gutters.
  static Widget constrain({
    required BuildContext context,
    required Widget child,
    double? maxWidth,
  }) {
    final pad = horizontalPadding(context);
    final cap = maxWidth ?? pageMaxWidth(context);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: pad),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: cap),
          child: child,
        ),
      ),
    );
  }
}

/// Centers children with a MediaQuery-based max content width.
class AdaptivePageBody extends StatelessWidget {
  /// Creates an adaptive page body.
  const AdaptivePageBody({
    super.key,
    required this.child,
    this.maxWidth,
  });

  final Widget child;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    return AdaptiveLayout.constrain(
      context: context,
      maxWidth: maxWidth,
      child: child,
    );
  }
}

/// Convenience access: `context.sq(72)`.
extension AdaptiveLayoutX on BuildContext {
  double sq(double phonePx) => AdaptiveLayout.s(this, phonePx);

  double get layoutScale => AdaptiveLayout.scale(this);

  bool get isTabletLayout => AdaptiveLayout.isTablet(this);
}
