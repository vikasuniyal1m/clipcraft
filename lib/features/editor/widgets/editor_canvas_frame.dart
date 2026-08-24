// Canvas preview frame — aspect box + scale/pan of media inside.

import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/editor_project.dart';
import 'editor_doodle_stage.dart';

/// Constrains [child] to the project canvas aspect ratio without overflowing.
///
/// Must be placed inside an [Expanded] or other bounded parent.
class EditorCanvasFrame extends StatelessWidget {
  /// Creates a canvas frame for [project] (or optional [canvasOverride]).
  const EditorCanvasFrame({
    super.key,
    required this.project,
    required this.child,
    this.canvasOverride,
    this.showPinchHint = false,
    this.showFrameBorder = false,
  });

  /// Project whose canvas ratio is applied when [canvasOverride] is null.
  final EditorProject project;

  /// Live draft canvas while the Canvas tool is open.
  final ProjectCanvas? canvasOverride;

  /// Preview content (video player or empty state).
  final Widget child;

  /// Shows “Pinch / drag to move” caption.
  final bool showPinchHint;

  /// Draws a subtle frame outline (Canvas tool open).
  final bool showFrameBorder;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final canvas = canvasOverride ?? project.canvas;
    final aspectRatio = canvas.width / canvas.height;

    return Center(
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final panX = canvas.contentOffsetX * constraints.maxWidth * 0.35;
            final panY = canvas.contentOffsetY * constraints.maxHeight * 0.35;

            return DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: showFrameBorder
                    ? Border.all(
                        color: home.linkTextColor.withValues(alpha: 0.55),
                        width: 1.5,
                      )
                    : Border.all(
                        color: home.cardShadowColor.withValues(alpha: 0.35),
                      ),
                boxShadow: [
                  BoxShadow(
                    color: home.cardShadowColor.withValues(alpha: 0.28),
                    blurRadius: 14,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Letterbox / empty: same theme + doodles as home.
                    if (showPinchHint)
                      const ColoredBox(color: Colors.black)
                    else
                      const EditorDoodleStage(),
                    Transform.translate(
                      offset: Offset(panX, panY),
                      filterQuality: FilterQuality.high,
                      child: Transform.scale(
                        scale: canvas.previewScale,
                        filterQuality: FilterQuality.high,
                        child: child,
                      ),
                    ),
                    if (showPinchHint)
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 10,
                        child: Text(
                          'Pinch to zoom in.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: home.brandTextColor.withValues(alpha: 0.85),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            shadows: [
                              Shadow(
                                color: home.createCardColor.withValues(
                                  alpha: 0.7,
                                ),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Shared decoration for preview / empty canvas surfaces.
BoxDecoration editorCanvasDecoration(BuildContext context) {
  final home = context.editorHomeTheme;
  return BoxDecoration(
    color: home.createCardColor.withValues(alpha: 0.85),
    borderRadius: BorderRadius.circular(AppConstants.defaultRadius),
    border: Border.all(
      color: home.cardShadowColor.withValues(alpha: 0.4),
    ),
  );
}
