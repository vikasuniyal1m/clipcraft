// Text inline panel — Add Text / Style / Transform / Timeline / Animation /
// Recent Styles / Fonts / Templates.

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
  });

  final VoidCallback onConfirm;
  final ValueChanged<EditorTextAction> onAction;
  final EditorTextAction selected;
  final String? selectedTextLayerId;
  final bool timelineTrimMode;
  final VoidCallback? onEditText;
  final VoidCallback? onDeleteText;
  final VoidCallback? onDuplicateText;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    final actions = <({
      EditorTextAction id,
      String label,
      IconData icon,
      Color color,
    })>[
      (
        id: EditorTextAction.addText,
        label: 'Add Text',
        icon: Icons.text_fields_rounded,
        color: home.actionVideoColor,
      ),
      (
        id: EditorTextAction.style,
        label: 'Style',
        icon: Icons.style_rounded,
        color: const Color(0xFF9333EA),
      ),
      (
        id: EditorTextAction.transform,
        label: 'Transform',
        icon: Icons.transform_rounded,
        color: const Color(0xFF10B981),
      ),
      (
        id: EditorTextAction.timeline,
        label: timelineTrimMode ? 'Trim On' : 'Timeline',
        icon: Icons.timeline_rounded,
        color: const Color(0xFFF59E0B),
      ),
      (
        id: EditorTextAction.animation,
        label: 'Animation',
        icon: Icons.animation_rounded,
        color: const Color(0xFFEC4899),
      ),
      (
        id: EditorTextAction.recentStyles,
        label: 'Recent',
        icon: Icons.format_paint_rounded,
        color: home.actionPhotoColor,
      ),
      (
        id: EditorTextAction.fonts,
        label: 'Fonts',
        icon: Icons.font_download_rounded,
        color: const Color(0xFF3B82F6),
      ),
      (
        id: EditorTextAction.templates,
        label: 'Templates',
        icon: Icons.dashboard_customize_rounded,
        color: home.actionCollageColor,
      ),
    ];

    return EditorToolPanelShell(
      title: 'Text',
      onConfirm: onConfirm,
      height: selectedTextLayerId != null ? 248 : 168,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 340;
          final iconSize = narrow ? 36.0 : 40.0;
          final tileWidth = narrow ? 64.0 : 72.0;

          return Column(
            children: [
              SizedBox(
                height: iconSize + 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                  itemCount: actions.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 4),
                  itemBuilder: (context, index) {
                    final action = actions[index];
                    final isSelected = selected == action.id ||
                        (action.id == EditorTextAction.timeline &&
                            timelineTrimMode);
                    return SizedBox(
                      width: tileWidth,
                      child: EditorToolActionTile(
                        label: action.label,
                        icon: action.icon,
                        color: action.color,
                        iconSize: iconSize,
                        selected: isSelected,
                        onTap: () => onAction(action.id),
                      ),
                    );
                  },
                ),
              ),
              if (selectedTextLayerId != null &&
                  onEditText != null &&
                  onDeleteText != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: _QuickAction(
                          icon: Icons.edit_rounded,
                          label: 'Edit',
                          color: home.linkTextColor,
                          iconSize: iconSize,
                          onTap: onEditText!,
                        ),
                      ),
                      if (onDuplicateText != null)
                        Expanded(
                          child: _QuickAction(
                            icon: Icons.content_copy_rounded,
                            label: 'Duplicate',
                            color: const Color(0xFF10B981),
                            iconSize: iconSize,
                            onTap: onDuplicateText!,
                          ),
                        ),
                      Expanded(
                        child: _QuickAction(
                          icon: Icons.delete_rounded,
                          label: 'Delete',
                          color: const Color(0xFFEF4444),
                          iconSize: iconSize,
                          onTap: onDeleteText!,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.iconSize,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final double iconSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: iconSize * 0.55),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 11,
                height: 1.15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
