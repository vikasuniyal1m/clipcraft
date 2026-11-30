// Compact editor chrome — back, title, undo/redo, export.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';

/// Top bar for [EditorScreen].
class EditorTopBar extends StatelessWidget {
  /// Creates the editor top bar.
  const EditorTopBar({
    super.key,
    required this.projectName,
    required this.canExport,
    required this.onBack,
    required this.onExport,
    this.onSave,
    this.canUndo = false,
    this.canRedo = false,
    this.onUndo,
    this.onRedo,
    this.immersivePreview = false,
    this.onToggleImmersivePreview,
  });

  /// Visible project title (ellipsized).
  final String projectName;

  /// When false, Export is shown disabled.
  final bool canExport;

  /// Pops the editor route.
  final VoidCallback onBack;

  /// Opens the existing export sheet.
  final VoidCallback onExport;

  /// Explicitly saves the current project draft to disk.
  final VoidCallback? onSave;

  final bool canUndo;
  final bool canRedo;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final bool immersivePreview;
  final VoidCallback? onToggleImmersivePreview;

  static const double _barHeight = 48;
  static const double _iconExtent = 40;
  static const Color _onBar = Color(0xFFF5F3FF);

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final barColor = Color.alphaBlend(
      const Color(0xCC0D0D0D),
      home.pageBackgroundGradientEnd,
    );
    final disabled = _onBar.withValues(alpha: 0.32);

    return ColoredBox(
      color: barColor,
      child: SizedBox(
        height: _barHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              _barIcon(
                tooltip: 'Back',
                icon: Icons.arrow_back_rounded,
                color: _onBar,
                onPressed: onBack,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    projectName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: _onBar,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                ),
              ),
              _barIcon(
                tooltip: 'Undo',
                icon: Icons.undo_rounded,
                color: canUndo ? _onBar : disabled,
                onPressed: canUndo ? onUndo : null,
              ),
              _barIcon(
                tooltip: 'Redo',
                icon: Icons.redo_rounded,
                color: canRedo ? _onBar : disabled,
                onPressed: canRedo ? onRedo : null,
              ),
              if (onToggleImmersivePreview != null)
                _barIcon(
                  tooltip: immersivePreview
                      ? 'Exit full preview'
                      : 'Full preview',
                  icon: immersivePreview
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                  color: _onBar,
                  onPressed: onToggleImmersivePreview,
                ),
              if (onSave != null)
                _barIcon(
                  tooltip: 'Save draft',
                  icon: Icons.save_outlined,
                  color: _onBar,
                  onPressed: onSave,
                ),
              TextButton(
                onPressed: canExport ? onExport : null,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, _iconExtent),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  'Export',
                  style: TextStyle(
                    color: canExport ? home.linkTextColor : disabled,
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _barIcon({
    required String tooltip,
    required IconData icon,
    required Color color,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: _iconExtent,
      height: _iconExtent,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints.tightFor(
          width: _iconExtent,
          height: _iconExtent,
        ),
        icon: Icon(icon, size: 22, color: color),
      ),
    );
  }
}
