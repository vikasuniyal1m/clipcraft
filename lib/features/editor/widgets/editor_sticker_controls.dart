// Sticker selection controls — compact single-row strip (like Text).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/sticker_layer.dart';
import 'editor_tool_action_tile.dart';
import 'editor_tool_panel_shell.dart';

/// Sticker tool choices shown in the editor strip.
enum EditorStickerAction {
  addSticker,
  emoji,
  gif,
  transform,
  animation,
  timeline,
}

/// Sticker selection controls — one compact horizontal strip.
class EditorStickerControls extends StatelessWidget {
  const EditorStickerControls({
    super.key,
    required this.onConfirm,
    required this.onAction,
    this.selected = EditorStickerAction.addSticker,
    this.selectedStickerLayerId,
    this.timelineTrimMode = false,
    this.compact = false,
    this.onEditSticker,
    this.onDeleteSticker,
    this.onDuplicateSticker,
    this.onBringToFront,
    this.onBringForward,
    this.onSendBackward,
    this.onSendToBack,
    this.selectedLayer,
    this.onOpacityChanged,
    this.onOpacityChangeEnd,
    this.onBlendMode,
  });

  final VoidCallback onConfirm;
  final ValueChanged<EditorStickerAction> onAction;
  final EditorStickerAction selected;
  final String? selectedStickerLayerId;
  final bool timelineTrimMode;
  final bool compact;
  final VoidCallback? onEditSticker;
  final VoidCallback? onDeleteSticker;
  final VoidCallback? onDuplicateSticker;
  final VoidCallback? onBringToFront;
  final VoidCallback? onBringForward;
  final VoidCallback? onSendBackward;
  final VoidCallback? onSendToBack;
  final StickerLayer? selectedLayer;
  final ValueChanged<double>? onOpacityChanged;
  final ValueChanged<double>? onOpacityChangeEnd;
  final ValueChanged<StickerBlendMode>? onBlendMode;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final hasSelection = selectedStickerLayerId != null;

    return EditorToolPanelShell(
      title: 'Sticker',
      onConfirm: onConfirm,
      // Single strip — Replace / Duplicate / Delete sit next to Add.
      height: compact ? 112 : 132,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 340;
          final iconSize = narrow ? 32.0 : 36.0;
          final tileWidth = narrow ? 56.0 : 62.0;

          final tiles = <Widget>[
            _tile(
              label: 'Add',
              icon: Icons.sticky_note_2_rounded,
              color: const Color(0xFF8B5CF6),
              iconSize: iconSize,
              tileWidth: tileWidth,
              selected: selected == EditorStickerAction.addSticker &&
                  !hasSelection,
              onTap: () => onAction(EditorStickerAction.addSticker),
            ),
            if (hasSelection && onEditSticker != null)
              _tile(
                label: 'Replace',
                icon: Icons.swap_horiz_rounded,
                color: home.linkTextColor,
                iconSize: iconSize,
                tileWidth: tileWidth,
                selected: false,
                onTap: onEditSticker!,
              ),
            if (hasSelection && onDuplicateSticker != null)
              _tile(
                label: 'Duplicate',
                icon: Icons.content_copy_rounded,
                color: const Color(0xFF10B981),
                iconSize: iconSize,
                tileWidth: tileWidth,
                selected: false,
                onTap: onDuplicateSticker!,
              ),
            if (hasSelection && onDeleteSticker != null)
              _tile(
                label: 'Delete',
                icon: Icons.delete_rounded,
                color: const Color(0xFFEF4444),
                iconSize: iconSize,
                tileWidth: tileWidth,
                selected: false,
                onTap: onDeleteSticker!,
              ),
            _tile(
              label: 'Emoji',
              icon: Icons.emoji_emotions_rounded,
              color: const Color(0xFFF59E0B),
              iconSize: iconSize,
              tileWidth: tileWidth,
              selected: selected == EditorStickerAction.emoji,
              onTap: () => onAction(EditorStickerAction.emoji),
            ),
            _tile(
              label: 'GIF',
              icon: Icons.gif_box_rounded,
              color: const Color(0xFFEC4899),
              iconSize: iconSize,
              tileWidth: tileWidth,
              selected: selected == EditorStickerAction.gif,
              onTap: () => onAction(EditorStickerAction.gif),
            ),
            _tile(
              label: 'Transform',
              icon: Icons.transform_rounded,
              color: const Color(0xFF10B981),
              iconSize: iconSize,
              tileWidth: tileWidth,
              selected: selected == EditorStickerAction.transform,
              onTap: () => onAction(EditorStickerAction.transform),
            ),
            _tile(
              label: 'Animation',
              icon: Icons.animation_rounded,
              color: const Color(0xFF6366F1),
              iconSize: iconSize,
              tileWidth: tileWidth,
              selected: selected == EditorStickerAction.animation,
              onTap: () => onAction(EditorStickerAction.animation),
            ),
            _tile(
              label: timelineTrimMode ? 'Trim On' : 'Timeline',
              icon: Icons.timeline_rounded,
              color: const Color(0xFFF59E0B),
              iconSize: iconSize,
              tileWidth: tileWidth,
              selected: selected == EditorStickerAction.timeline ||
                  timelineTrimMode,
              onTap: () => onAction(EditorStickerAction.timeline),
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
