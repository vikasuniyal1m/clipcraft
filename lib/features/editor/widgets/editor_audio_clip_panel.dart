// Audio clip actions shown when a timeline music clip is selected.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import 'editor_tool_action_tile.dart';
import 'editor_tool_panel_shell.dart';

/// Clip-level audio edits.
enum EditorAudioClipAction {
  volume,
  trim,
  split,
  fade,
  speed,
  tone,
  beat,
  replace,
  duplicate,
  delete,
}

/// Horizontal action strip for a selected audio clip.
class EditorAudioClipPanel extends StatelessWidget {
  const EditorAudioClipPanel({
    super.key,
    required this.onConfirm,
    required this.onAction,
    this.selected,
  });

  final VoidCallback onConfirm;
  final ValueChanged<EditorAudioClipAction> onAction;
  final EditorAudioClipAction? selected;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final actions = <({
      EditorAudioClipAction id,
      String label,
      IconData icon,
      Color color,
    })>[
      (
        id: EditorAudioClipAction.volume,
        label: 'Volume',
        icon: Icons.volume_up_rounded,
        color: home.actionVideoColor,
      ),
      (
        id: EditorAudioClipAction.trim,
        label: 'Trim',
        icon: Icons.content_cut_rounded,
        color: home.actionPhotoColor,
      ),
      (
        id: EditorAudioClipAction.split,
        label: 'Split',
        icon: Icons.call_split_rounded,
        color: home.linkTextColor,
      ),
      (
        id: EditorAudioClipAction.fade,
        label: 'Fade',
        icon: Icons.gradient_rounded,
        color: home.actionCollageColor,
      ),
      (
        id: EditorAudioClipAction.speed,
        label: 'Speed',
        icon: Icons.speed_rounded,
        color: home.actionVideoColor,
      ),
      (
        id: EditorAudioClipAction.tone,
        label: 'Tone',
        icon: Icons.graphic_eq_rounded,
        color: home.actionCollageColor,
      ),
      (
        id: EditorAudioClipAction.beat,
        label: 'Beat',
        icon: Icons.graphic_eq,
        color: home.linkTextColor,
      ),
      (
        id: EditorAudioClipAction.replace,
        label: 'Replace',
        icon: Icons.swap_horiz_rounded,
        color: home.actionPhotoColor,
      ),
      (
        id: EditorAudioClipAction.duplicate,
        label: 'Duplicate',
        icon: Icons.copy_rounded,
        color: home.linkTextColor,
      ),
      (
        id: EditorAudioClipAction.delete,
        label: 'Delete',
        icon: Icons.delete_outline_rounded,
        color: const Color(0xFFEF4444),
      ),
    ];

    return EditorToolPanelShell(
      title: 'Audio clip',
      onConfirm: onConfirm,
      height: 148,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: actions.length,
          separatorBuilder: (_, _) => const SizedBox(width: 2),
          itemBuilder: (context, index) {
            final action = actions[index];
            return SizedBox(
              width: 72,
              child: EditorToolActionTile(
                label: action.label,
                icon: action.icon,
                color: action.color,
                iconSize: 40,
                showAddBadge: false,
                selected: selected == action.id,
                onTap: () => onAction(action.id),
              ),
            );
          },
        ),
      ),
    );
  }
}
