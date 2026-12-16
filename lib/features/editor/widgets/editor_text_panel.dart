// Text inline panel — compact action strip (Add / Edit / Style / …).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import 'editor_tool_action_tile.dart';
import 'editor_tool_panel_shell.dart';

/// Text tool choices shown in the editor strip.
enum EditorTextAction {
  addText,
  style,
  transform,
  timeline,
  animation,
  recentStyles,
  fonts,
  templates,
  introOutro,
}

/// Inline Text chrome under the preview (reuses [EditorToolPanelShell]).
class EditorTextPanel extends StatelessWidget {
  const EditorTextPanel({
    super.key,
    required this.onConfirm,
    required this.onAction,
    this.selected = EditorTextAction.addText,
    this.selectedTextLayerId,
    this.timelineTrimMode = false,
    this.onEditText,
    this.onDeleteText,
    this.onDuplicateText,
    this.isCaptionSelected = false,
    this.captionCount = 0,
    this.onClearCaptions,
  });

  final VoidCallback onConfirm;
  final ValueChanged<EditorTextAction> onAction;
  final EditorTextAction selected;
  final String? selectedTextLayerId;
  final bool timelineTrimMode;
  final VoidCallback? onEditText;
  final VoidCallback? onDeleteText;
  final VoidCallback? onDuplicateText;
  final bool isCaptionSelected;
  final int captionCount;
  final VoidCallback? onClearCaptions;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final hasSelection = selectedTextLayerId != null;

    return EditorToolPanelShell(
      title: isCaptionSelected ? 'Caption' : 'Text',
      onConfirm: onConfirm,
      // One compact strip — Edit/Delete/Clear All sit up front when selected.
      height: 132,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 340;
          final iconSize = narrow ? 32.0 : 36.0;
          final tileWidth = narrow ? 56.0 : 62.0;

          final tiles = <Widget>[
            _tile(
              label: 'Add Text',
              icon: Icons.text_fields_rounded,
              color: home.actionVideoColor,
              iconSize: iconSize,
              tileWidth: tileWidth,
              selected: selected == EditorTextAction.addText && !hasSelection,
              onTap: () => onAction(EditorTextAction.addText),
            ),
            if (hasSelection && onEditText != null)
              _tile(
                label: 'Edit',
                icon: Icons.edit_rounded,
                color: home.linkTextColor,
                iconSize: iconSize,
                tileWidth: tileWidth,
                selected: false,
                onTap: onEditText!,
              ),
            if (hasSelection && onDeleteText != null)
              _tile(
                label: 'Delete',
                icon: Icons.delete_rounded,
                color: const Color(0xFFEF4444),
                iconSize: iconSize,
                tileWidth: tileWidth,
                selected: false,
                onTap: onDeleteText!,
              ),
            if (isCaptionSelected &&
                captionCount > 1 &&
                onClearCaptions != null)
              _tile(
                label: 'Clear All',
                icon: Icons.delete_sweep_rounded,
                color: const Color(0xFFDC2626),
                iconSize: iconSize,
                tileWidth: tileWidth,
                selected: false,
                onTap: onClearCaptions!,
              ),
            _tile(
              label: 'Style',
              icon: Icons.style_rounded,
              color: const Color(0xFF9333EA),
              iconSize: iconSize,
              tileWidth: tileWidth,
              selected: selected == EditorTextAction.style,
              onTap: () => onAction(EditorTextAction.style),
            ),
            _tile(
              label: 'Transform',
              icon: Icons.transform_rounded,
              color: const Color(0xFF10B981),
              iconSize: iconSize,
              tileWidth: tileWidth,
              selected: selected == EditorTextAction.transform,
              onTap: () => onAction(EditorTextAction.transform),
            ),
            if (hasSelection && onDuplicateText != null)
              _tile(
                label: 'Duplicate',
                icon: Icons.content_copy_rounded,
                color: const Color(0xFF10B981),
                iconSize: iconSize,
                tileWidth: tileWidth,
                selected: false,
                onTap: onDuplicateText!,
              ),
            _tile(
              label: timelineTrimMode ? 'Trim On' : 'Timeline',
              icon: Icons.timeline_rounded,
              color: const Color(0xFFF59E0B),
              iconSize: iconSize,
              tileWidth: tileWidth,
              selected: selected == EditorTextAction.timeline || timelineTrimMode,
              onTap: () => onAction(EditorTextAction.timeline),
            ),
            _tile(
              label: 'Animation',
              icon: Icons.animation_rounded,
              color: const Color(0xFFEC4899),
              iconSize: iconSize,
              tileWidth: tileWidth,
              selected: selected == EditorTextAction.animation,
              onTap: () => onAction(EditorTextAction.animation),
            ),
            _tile(
              label: 'Recent',
              icon: Icons.format_paint_rounded,
              color: home.actionPhotoColor,
              iconSize: iconSize,
              tileWidth: tileWidth,
              selected: selected == EditorTextAction.recentStyles,
              onTap: () => onAction(EditorTextAction.recentStyles),
            ),
            _tile(
              label: 'Fonts',
              icon: Icons.font_download_rounded,
              color: const Color(0xFF3B82F6),
              iconSize: iconSize,
              tileWidth: tileWidth,
              selected: selected == EditorTextAction.fonts,
              onTap: () => onAction(EditorTextAction.fonts),
            ),
            _tile(
              label: 'Templates',
              icon: Icons.dashboard_customize_rounded,
              color: home.actionCollageColor,
              iconSize: iconSize,
              tileWidth: tileWidth,
              selected: selected == EditorTextAction.templates,
              onTap: () => onAction(EditorTextAction.templates),
            ),
            _tile(
              label: 'Intro',
              icon: Icons.movie_creation_outlined,
              color: const Color(0xFFF97316),
              iconSize: iconSize,
              tileWidth: tileWidth,
              selected: selected == EditorTextAction.introOutro,
              onTap: () => onAction(EditorTextAction.introOutro),
            ),
          ];

          return ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
            itemCount: tiles.length,
            separatorBuilder: (_, _) => const SizedBox(width: 4),
            itemBuilder: (context, index) => tiles[index],
          );
        },
      ),
    );
  }

  Widget _tile({
    required String label,
    required IconData icon,
    required Color color,
    required double iconSize,
    required double tileWidth,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: tileWidth,
      child: EditorToolActionTile(
        label: label,
        icon: icon,
        color: color,
        iconSize: iconSize,
        selected: selected,
        onTap: onTap,
      ),
    );
  }
}
