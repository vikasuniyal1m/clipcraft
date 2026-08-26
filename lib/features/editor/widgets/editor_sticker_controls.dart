// Sticker selection controls — Add / Emoji / GIF / Transform / Timeline + layer ops.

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

/// Sticker selection controls shown when a sticker is selected.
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
  /// When true, only the top action strip is shown (browser/transform open).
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

    final actions = <({
      EditorStickerAction id,
      String label,
      IconData icon,
      Color color,
    })>[
      (
        id: EditorStickerAction.addSticker,
        label: 'Add',
        icon: Icons.sticky_note_2_rounded,
        color: const Color(0xFF8B5CF6),
      ),
      (
        id: EditorStickerAction.emoji,
        label: 'Emoji',
        icon: Icons.emoji_emotions_rounded,
        color: const Color(0xFFF59E0B),
      ),
      (
        id: EditorStickerAction.gif,
        label: 'GIF',
        icon: Icons.gif_box_rounded,
        color: const Color(0xFFEC4899),
      ),
      (
        id: EditorStickerAction.transform,
        label: 'Transform',
        icon: Icons.transform_rounded,
        color: const Color(0xFF10B981),
      ),
      (
        id: EditorStickerAction.animation,
        label: 'Animation',
        icon: Icons.animation_rounded,
        color: const Color(0xFF6366F1),
      ),
      (
        id: EditorStickerAction.timeline,
        label: timelineTrimMode ? 'Trim On' : 'Timeline',
        icon: Icons.timeline_rounded,
        color: const Color(0xFFF59E0B),
      ),
    ];

    final hasSelection = selectedStickerLayerId != null;
    final showDetails = !compact && hasSelection;
    return EditorToolPanelShell(
      title: 'Sticker',
      onConfirm: onConfirm,
      height: compact
          ? 112
          : showDetails
              ? 340
              : 160,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 340;
          final iconSize = narrow ? 36.0 : 40.0;
          final tileWidth = narrow ? 64.0 : 72.0;

          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                          (action.id == EditorStickerAction.timeline &&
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
                if (showDetails &&
                    onEditSticker != null &&
                    onDeleteSticker != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                    child: Row(
                      children: [
                        _QuickTile(
                          icon: Icons.swap_horiz_rounded,
                          label: 'Replace',
                          color: home.linkTextColor,
                          iconSize: iconSize,
                          onTap: onEditSticker!,
                        ),
                        if (onDuplicateSticker != null)
                          _QuickTile(
                            icon: Icons.content_copy_rounded,
                            label: 'Duplicate',
                            color: const Color(0xFF10B981),
                            iconSize: iconSize,
                            onTap: onDuplicateSticker!,
                          ),
                        _QuickTile(
                          icon: Icons.delete_rounded,
                          label: 'Delete',
                          color: const Color(0xFFEF4444),
                          iconSize: iconSize,
                          onTap: onDeleteSticker!,
                        ),
                      ],
                    ),
                  ),
                if (showDetails &&
                    onBringToFront != null &&
                    onBringForward != null &&
                    onSendBackward != null &&
                    onSendToBack != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
                    child: Row(
                      children: [
                        _OrderTile(
                          label: 'Front',
                          icon: Icons.flip_to_front_rounded,
                          onTap: onBringToFront!,
                          iconSize: iconSize,
                        ),
                        _OrderTile(
                          label: 'Forward',
                          icon: Icons.keyboard_arrow_up_rounded,
                          onTap: onBringForward!,
                          iconSize: iconSize,
                        ),
                        _OrderTile(
                          label: 'Backward',
                          icon: Icons.keyboard_arrow_down_rounded,
                          onTap: onSendBackward!,
                          iconSize: iconSize,
                        ),
                        _OrderTile(
                          label: 'Back',
                          icon: Icons.flip_to_back_rounded,
                          onTap: onSendToBack!,
                          iconSize: iconSize,
                        ),
                      ],
                    ),
                  ),
                if (showDetails &&
                    selectedLayer != null &&
                    onOpacityChanged != null &&
                    onOpacityChangeEnd != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                    child: _StickerAppearanceControls(
                      layer: selectedLayer!,
                      onOpacityChanged: onOpacityChanged!,
                      onOpacityChangeEnd: onOpacityChangeEnd!,
                      onBlendMode: onBlendMode,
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

class _QuickTile extends StatelessWidget {
  const _QuickTile({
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
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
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
      ),
    );
  }
}

class _OrderTile extends StatelessWidget {
  const _OrderTile({
    required this.label,
    required this.icon,
    required this.onTap,
    required this.iconSize,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
            children: [
              Icon(icon, color: home.brandTextColor, size: iconSize * 0.55),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  color: home.brandTextColor,
                  fontSize: 11,
                  height: 1.15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StickerAppearanceControls extends StatelessWidget {
  const _StickerAppearanceControls({
    required this.layer,
    required this.onOpacityChanged,
    required this.onOpacityChangeEnd,
    this.onBlendMode,
  });

  final StickerLayer layer;
  final ValueChanged<double> onOpacityChanged;
  final ValueChanged<double> onOpacityChangeEnd;
  final ValueChanged<StickerBlendMode>? onBlendMode;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final opacity = layer.opacity.clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Opacity',
              style: TextStyle(
                color: home.brandTextColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            Text(
              '${(opacity * 100).round()}%',
              style: TextStyle(
                color: home.brandTextColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: home.linkTextColor,
            inactiveTrackColor: home.linkTextColor.withValues(alpha: 0.22),
            thumbColor: home.linkTextColor,
            trackHeight: 3,
          ),
          child: Slider(
            value: opacity,
            min: 0,
            max: 1,
            divisions: 100,
            onChanged: onOpacityChanged,
            onChangeEnd: onOpacityChangeEnd,
          ),
        ),
        if (onBlendMode != null) ...[
          Text(
            'Blend',
            style: TextStyle(
              color: home.brandTextColor,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final mode in StickerBlendMode.values)
                GestureDetector(
                  onTap: () => onBlendMode!(mode),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: layer.blendMode == mode
                          ? home.linkTextColor.withValues(alpha: 0.18)
                          : home.cardShadowColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: layer.blendMode == mode
                            ? home.linkTextColor
                            : home.cardShadowColor.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      stickerBlendModeLabel(mode),
                      style: TextStyle(
                        color: layer.blendMode == mode
                            ? home.linkTextColor
                            : home.brandTextColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
