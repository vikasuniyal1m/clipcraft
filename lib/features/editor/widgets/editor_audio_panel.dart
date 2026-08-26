// Audio inline panel — Music / Effects / Record / Extract / Volume (UI shell).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import 'editor_tool_action_tile.dart';
import 'editor_tool_panel_shell.dart';

/// Audio tool choices shown in the editor strip.
enum EditorAudioAction {
  music,
  effects,
  record,
  extractAudio,
  volume,
}

/// Inline Audio chrome under the preview (reuses [EditorToolPanelShell]).
class EditorAudioPanel extends StatelessWidget {
  const EditorAudioPanel({
    super.key,
    required this.onConfirm,
    required this.onAction,
    this.selected = EditorAudioAction.music,
    this.busy = false,
  });

  final VoidCallback onConfirm;
  final ValueChanged<EditorAudioAction> onAction;
  final EditorAudioAction selected;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    final actions = <({
      EditorAudioAction id,
      String label,
      IconData icon,
      Color color,
    })>[
      (
        id: EditorAudioAction.music,
        label: 'Music',
        icon: Icons.music_note_rounded,
        color: home.actionVideoColor,
      ),
      (
        id: EditorAudioAction.effects,
        label: 'Effects',
        icon: Icons.graphic_eq_rounded,
        color: home.actionPhotoColor,
      ),
      (
        id: EditorAudioAction.record,
        label: 'Record',
        icon: Icons.mic_rounded,
        color: const Color(0xFFEF4444),
      ),
      (
        id: EditorAudioAction.extractAudio,
        label: 'Extract Audio',
        icon: Icons.audio_file_rounded,
        color: home.actionCollageColor,
      ),
      (
        id: EditorAudioAction.volume,
        label: 'Volume',
        icon: Icons.tune_rounded,
        color: home.linkTextColor,
      ),
    ];

    return EditorToolPanelShell(
      title: 'Audio',
      onConfirm: onConfirm,
      height: 148,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 360;
          final iconSize = narrow ? 36.0 : 42.0;

          return Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Row(
              children: [
                for (final action in actions)
                  Expanded(
                    child: EditorToolActionTile(
                      label: action.label,
                      icon: action.icon,
                      color: action.color,
                      iconSize: iconSize,
                      selected: selected == action.id,
                      enabled: !busy,
                      showAddBadge: action.id == EditorAudioAction.record ||
                          action.id == EditorAudioAction.extractAudio,
                      onTap: () => onAction(action.id),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
