// Canvas preview frame — aspect box + scale/pan of media inside.

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/editor_project.dart';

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
                    _CanvasLetterboxBackground(canvas: canvas, child: child),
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

class _CanvasLetterboxBackground extends StatelessWidget {
  const _CanvasLetterboxBackground({
    required this.canvas,
    required this.child,
  });

  final ProjectCanvas canvas;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final fill = canvas.backgroundFill;
    if (fill == 'blur') {
      return Stack(
        fit: StackFit.expand,
        children: [
          Transform.scale(
            scale: 1.35,
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: child,
            ),
          ),
          ColoredBox(color: Colors.black.withValues(alpha: 0.28)),
        ],
      );
    }
    if (fill == 'gradient') {
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              _hexColor(canvas.backgroundColor),
              _hexColor(canvas.backgroundColorB),
            ],
          ),
        ),
      );
    }
    return ColoredBox(color: _hexColor(canvas.backgroundColor));
  }
}

Color _hexColor(String hex) {
  var cleaned = hex.replaceFirst('#', '');
  if (cleaned.length == 6) cleaned = 'FF$cleaned';
  return Color(int.tryParse(cleaned, radix: 16) ?? 0xFF000000);
}
