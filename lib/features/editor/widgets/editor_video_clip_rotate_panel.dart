// Rotate / Flip subpanel for a selected video clip (InShot-style).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import 'editor_tool_action_tile.dart';
import 'editor_tool_panel_shell.dart';

/// Choices inside the Rotate tool.
enum EditorVideoClipRotateAction {
  flip,
  rotate,
}

/// Two-option strip: Flip (mirror) + Rotate 90°.
class EditorVideoClipRotatePanel extends StatelessWidget {
  const EditorVideoClipRotatePanel({
    super.key,
    required this.onConfirm,
    required this.onBack,
    required this.onAction,
    required this.flipHorizontal,
    required this.rotationDegrees,
  });

  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<EditorVideoClipRotateAction> onAction;
  final bool flipHorizontal;
  final int rotationDegrees;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final rot = ((rotationDegrees % 360) + 360) % 360;

    return EditorToolPanelShell(
      title: 'Rotate',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 168,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
        child: Column(
          children: [
            Text(
              flipHorizontal
                  ? 'Flipped · $rot°'
                  : '$rot°',
              style: TextStyle(
                color: home.brandTextColor.withValues(alpha: 0.7),
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: EditorToolActionTile(
                      label: 'Flip',
                      icon: Icons.flip_rounded,
                      color: home.actionPhotoColor,
                      iconSize: 44,
                      showAddBadge: false,
                      selected: flipHorizontal,
                      onTap: () => onAction(EditorVideoClipRotateAction.flip),
                    ),
                  ),
                  Expanded(
                    child: EditorToolActionTile(
                      label: 'Rotate',
                      icon: Icons.rotate_90_degrees_cw_rounded,
                      color: home.linkTextColor,
                      iconSize: 44,
                      showAddBadge: false,
                      onTap: () => onAction(EditorVideoClipRotateAction.rotate),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
