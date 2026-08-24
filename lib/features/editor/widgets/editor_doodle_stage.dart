// Reusable themed gradient + static doodles (same assets as home).

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/theme/editor_home_theme.dart';

/// Soft branded stage for preview letterbox / empty media areas.
///
/// Reuses [EditorHomeTheme.doodleAssets] — not the physics aquarium, just a
/// lightweight wash so violet voids match the home look.
class EditorDoodleStage extends StatelessWidget {
  const EditorDoodleStage({
    super.key,
    this.dense = false,
  });

  /// Slightly more doodles for large empty preview.
  final bool dense;

  static const _layout = <({double x, double y, double s, double r})>[
    (x: 0.08, y: 0.10, s: 0.9, r: -0.2),
    (x: 0.78, y: 0.08, s: 1.0, r: 0.18),
    (x: 0.42, y: 0.18, s: 0.75, r: 0.1),
    (x: 0.12, y: 0.42, s: 0.95, r: -0.15),
    (x: 0.72, y: 0.38, s: 0.85, r: 0.22),
    (x: 0.48, y: 0.55, s: 0.7, r: -0.08),
    (x: 0.18, y: 0.72, s: 0.88, r: 0.16),
    (x: 0.68, y: 0.70, s: 1.05, r: -0.12),
    (x: 0.40, y: 0.82, s: 0.8, r: 0.2),
    (x: 0.88, y: 0.55, s: 0.72, r: -0.25),
    (x: 0.05, y: 0.88, s: 0.78, r: 0.12),
    (x: 0.55, y: 0.05, s: 0.68, r: -0.3),
  ];

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    const assets = EditorHomeTheme.doodleAssets;
    final tint = home.doodleColor.withValues(alpha: home.doodleOpacity);
    final slots = dense ? _layout : _layout.take(8).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        final base = (w < h ? w : h) * 0.12;
        final size = base.clamp(28.0, home.doodleBaseSize * 1.1);

        return Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(gradient: home.pageGradient),
            ),
            // Soft glass so video still reads clearly on top.
            ColoredBox(
              color: home.createCardColor.withValues(alpha: 0.28),
            ),
            for (var i = 0; i < slots.length; i++)
              Positioned(
                left: slots[i].x * w - size * 0.35,
                top: slots[i].y * h - size * 0.35,
                child: Transform.rotate(
                  angle: slots[i].r,
                  child: SvgPicture.asset(
                    assets[i % assets.length],
                    width: size * slots[i].s,
                    height: size * slots[i].s,
                    colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
