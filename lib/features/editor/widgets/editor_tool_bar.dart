// InShot-style horizontal tool strip — themed to [EditorHomeTheme].

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../../core/utils/adaptive_layout.dart';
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
    tool: EditorTool.clip,
    label: 'Clip',
    icon: Icons.movie_outlined,
  ),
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
    tool: EditorTool.volume,
    label: 'Volume',
    icon: Icons.volume_up_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.rotate,
    label: 'Rotate',
    icon: Icons.rotate_90_degrees_cw_outlined,
  ),
  _ToolSpec(
    tool: EditorTool.reverse,
    label: 'Reverse',
    icon: Icons.replay_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.freeze,
    label: 'Freeze',
    icon: Icons.ac_unit_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.duplicate,
    label: 'Duplicate',
    icon: Icons.copy_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.stabilize,
    label: 'Stabilizer',
    icon: Icons.motion_photos_on_outlined,
  ),
  _ToolSpec(
    tool: EditorTool.opacity,
    label: 'Opacity',
    icon: Icons.opacity_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.capture,
    label: 'Capture',
    icon: Icons.photo_camera_outlined,
  ),
  _ToolSpec(
    tool: EditorTool.switchFocus,
    label: 'Switch',
    icon: Icons.swap_horiz_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.mask,
    label: 'Mask',
    icon: Icons.interests_outlined,
  ),
  _ToolSpec(
    tool: EditorTool.precut,
    label: 'Precut',
    icon: Icons.content_cut_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.replace,
    label: 'Replace',
    icon: Icons.find_replace_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.voiceEffect,
    label: 'Voice Effect',
    icon: Icons.record_voice_over_outlined,
  ),
  _ToolSpec(
    tool: EditorTool.background,
    label: 'Background',
    icon: Icons.wallpaper_outlined,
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
    icon: Icons.auto_fix_high_rounded,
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = context.editorHomeTheme;
    final selected = ref.watch(selectedEditorToolProvider);
    final itemWidth = AdaptiveLayout.toolTileWidth(context);
    final iconSize = AdaptiveLayout.s(context, 24);
    final barHeight = AdaptiveLayout.s(context, 76);
    final radius = AdaptiveLayout.s(context, 12);

    return SizedBox(
      height: barHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.symmetric(
          horizontal: AdaptiveLayout.s(context, 10),
          vertical: AdaptiveLayout.s(context, 6),
        ),
        itemCount: _tools.length,
        separatorBuilder: (_, _) =>
            SizedBox(width: AdaptiveLayout.s(context, 2)),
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
            key: Key('tool_${spec.label.toLowerCase()}'),
            color: isSelected
                ? home.linkTextColor.withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(radius),
            child: InkWell(
              onTap: enabled
                  ? () {
                      ref.read(selectedEditorToolProvider.notifier).state =
                          isSelected ? null : spec.tool;
                      onToolTap(spec.tool, true);
                    }
                  : null,
              borderRadius: BorderRadius.circular(radius),
              splashColor: home.linkTextColor.withValues(alpha: 0.16),
              highlightColor: home.linkTextColor.withValues(alpha: 0.08),
              child: SizedBox(
                width: itemWidth,
                height: barHeight - AdaptiveLayout.s(context, 12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(spec.icon, color: color, size: iconSize),
                    SizedBox(height: AdaptiveLayout.s(context, 4)),
                    Text(
                      spec.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: color,
                        fontSize: AdaptiveLayout.s(context, 11),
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
