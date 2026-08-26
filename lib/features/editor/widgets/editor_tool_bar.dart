// InShot-style horizontal tool strip — themed to [EditorHomeTheme].

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../providers/editor_playback_provider.dart';

class _ToolSpec {
  const _ToolSpec({
    required this.tool,
    required this.label,
    required this.icon,
  });

  final EditorTool tool;
  final String label;
  final IconData icon;
}

const _tools = <_ToolSpec>[
  _ToolSpec(
    tool: EditorTool.canvas,
    label: 'Canvas',
    icon: Icons.crop_square_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.audio,
    label: 'Audio',
    icon: Icons.music_note_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.text,
    label: 'Text',
    icon: Icons.text_fields_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.sticker,
    label: 'Sticker',
    icon: Icons.emoji_emotions_outlined,
  ),
  _ToolSpec(
    tool: EditorTool.filter,
    label: 'Filter',
    icon: Icons.filter_vintage_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.effect,
    label: 'Effect',
    icon: Icons.auto_awesome,
  ),
  _ToolSpec(
    tool: EditorTool.edit,
    label: 'Crop',
    icon: Icons.crop_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.speed,
    label: 'Speed',
    icon: Icons.speed_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.transition,
    label: 'Transition',
    icon: Icons.movie_filter_outlined,
  ),
  _ToolSpec(
    tool: EditorTool.pip,
    label: 'PIP',
    icon: Icons.picture_in_picture_alt_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.ai,
    label: 'AI',
    icon: Icons.psychology_alt_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.more,
    label: 'More',
    icon: Icons.more_horiz_rounded,
  ),
];

/// Scrollable InShot-like feature tools under the playback row.
class EditorToolBar extends ConsumerWidget {
  const EditorToolBar({
    super.key,
    required this.onToolTap,
    this.speedEnabled = false,
  });

  final void Function(EditorTool tool, bool available) onToolTap;
  final bool speedEnabled;

  static const double _itemWidth = 68;
  static const double _iconSize = 24;
  static const double _barHeight = 76;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = context.editorHomeTheme;
    final selected = ref.watch(selectedEditorToolProvider);

    return SizedBox(
      height: _barHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        itemCount: _tools.length,
        separatorBuilder: (_, _) => const SizedBox(width: 2),
        itemBuilder: (context, index) {
          final spec = _tools[index];
          final isSpeed = spec.tool == EditorTool.speed;
          final enabled = !isSpeed || speedEnabled;
          final isSelected = selected == spec.tool;
          final color = !enabled
              ? home.actionLabelColor.withValues(alpha: 0.28)
              : isSelected
                  ? home.linkTextColor
                  : home.actionLabelColor;

          return Material(
            color: isSelected
                ? home.linkTextColor.withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              onTap: enabled
                  ? () {
                      ref.read(selectedEditorToolProvider.notifier).state =
                          isSelected ? null : spec.tool;
                      onToolTap(spec.tool, true);
                    }
                  : null,
              borderRadius: BorderRadius.circular(12),
              splashColor: home.linkTextColor.withValues(alpha: 0.16),
              highlightColor: home.linkTextColor.withValues(alpha: 0.08),
              child: SizedBox(
                width: _itemWidth,
                height: _barHeight - 12,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(spec.icon, color: color, size: _iconSize),
                    const SizedBox(height: 4),
                    Text(
                      spec.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: color,
                        fontSize: 11,
                        height: 1.1,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
