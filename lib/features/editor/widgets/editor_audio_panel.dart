// Audio inline panel — Music / Effects / Record / AI Speech (+ Edit / Volume).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import 'editor_tool_action_tile.dart';
import 'editor_tool_panel_shell.dart';

/// Audio tool choices shown in the editor strip.
enum EditorAudioAction {
  music,
  effects,
  record,
  aiSpeech,
  edit,
  volume,
}

/// Inline Audio chrome under the preview (reuses [EditorToolPanelShell]).
class EditorAudioPanel extends StatelessWidget {
  const EditorAudioPanel({
    super.key,
    required this.onConfirm,
    required this.onAction,
    this.hasMusic = false,
    this.selected = EditorAudioAction.music,
  });

  final VoidCallback onConfirm;
  final ValueChanged<EditorAudioAction> onAction;
  final bool hasMusic;
  final EditorAudioAction selected;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    final actions = <({
      EditorAudioAction id,
      String label,
      IconData icon,
      Color color,
      bool addBadge,
    })>[
      (
        id: EditorAudioAction.music,
        label: 'Music',
        icon: Icons.music_note_rounded,
        color: home.actionVideoColor,
        addBadge: true,
      ),
      (
        id: EditorAudioAction.effects,
        label: 'Effects',
        icon: Icons.auto_awesome,
        color: home.actionPhotoColor,
        addBadge: true,
      ),
      (
        id: EditorAudioAction.record,
        label: 'Record',
        icon: Icons.mic_rounded,
        color: const Color(0xFFEF4444),
        addBadge: true,
      ),
      (
        id: EditorAudioAction.aiSpeech,
        label: 'AI Speech',
        icon: Icons.record_voice_over_rounded,
        color: home.actionCollageColor,
        addBadge: true,
      ),
      if (hasMusic) ...[
        (
          id: EditorAudioAction.edit,
          label: 'Edit',
          icon: Icons.edit_rounded,
          color: home.actionLabelColor,
          addBadge: false,
        ),
        (
          id: EditorAudioAction.volume,
          label: 'Volume',
          icon: Icons.volume_up_rounded,
          color: home.actionLabelColor,
          addBadge: false,
        ),
      ],
    ];

    return EditorToolPanelShell(
      title: 'Audio',
      onConfirm: onConfirm,
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        itemCount: actions.length,
        separatorBuilder: (_, _) => const SizedBox(width: 4),
        itemBuilder: (context, index) {
          final action = actions[index];
          final isSelected = selected == action.id;
          return SizedBox(
            width: 72,
            child: EditorToolActionTile(
              label: action.label,
              icon: action.icon,
              color: isSelected ? action.color : action.color.withValues(alpha: 0.75),
              showAddBadge: action.addBadge,
              onTap: () => onAction(action.id),
            ),
          );
        },
      ),
    );
  }
}
