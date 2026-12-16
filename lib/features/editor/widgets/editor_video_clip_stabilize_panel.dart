// Stabilizer level panel for a selected video clip (InShot-style).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../utils/stabilize_clip_bake.dart';
import 'editor_tool_action_tile.dart';
import 'editor_tool_panel_shell.dart';

/// Original · Low · Standard · Most Stable.
class EditorVideoClipStabilizePanel extends StatelessWidget {
  const EditorVideoClipStabilizePanel({
    super.key,
    required this.level,
    required this.busy,
    required this.onConfirm,
    required this.onBack,
    required this.onLevelSelected,
  });

  final StabilizeLevel level;
  final bool busy;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<StabilizeLevel> onLevelSelected;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return EditorToolPanelShell(
      title: 'Stabilizer',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 168,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
        child: Column(
          children: [
            Text(
              busy ? 'Stabilizing…' : level.label,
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
                  for (final option in StabilizeLevel.values)
                    Expanded(
                      child: EditorToolActionTile(
                        label: option.label,
                        icon: switch (option) {
                          StabilizeLevel.original =>
                            Icons.videocam_outlined,
                          StabilizeLevel.low => Icons.graphic_eq_rounded,
                          StabilizeLevel.standard =>
                            Icons.motion_photos_on_rounded,
                          StabilizeLevel.mostStable =>
                            Icons.motion_photos_auto_rounded,
                        },
                        color: home.actionVideoColor,
                        iconSize: 40,
                        showAddBadge: false,
                        selected: level == option,
                        enabled: !busy,
                        onTap: () => onLevelSelected(option),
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
