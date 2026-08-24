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
    this.available = false,
  });

  final EditorTool tool;
  final String label;
  final IconData icon;
  final bool available;
}

const _tools = <_ToolSpec>[
  _ToolSpec(
    tool: EditorTool.canvas,
    label: 'Canvas',
    icon: Icons.crop_square_rounded,
    available: true,
  ),
  _ToolSpec(
    tool: EditorTool.audio,
    label: 'Audio',
    icon: Icons.music_note_rounded,
    available: true,
  ),
  _ToolSpec(
    tool: EditorTool.sticker,
    label: 'Sticker',
    icon: Icons.emoji_emotions_outlined,
  ),
  _ToolSpec(
    tool: EditorTool.text,
    label: 'Text',
    icon: Icons.text_fields_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.effect,
    label: 'Effect',
    icon: Icons.auto_awesome,
  ),
  _ToolSpec(
    tool: EditorTool.filter,
    label: 'Filter',
    icon: Icons.filter_vintage_rounded,
  ),
  _ToolSpec(
    tool: EditorTool.pip,
    label: 'PIP',
    icon: Icons.picture_in_picture_alt_outlined,
  ),
];

/// Scrollable InShot-like feature tools under the playback row.
class EditorToolBar extends ConsumerWidget {
  const EditorToolBar({
    super.key,
    required this.onToolTap,
  });

  final void Function(EditorTool tool, bool available) onToolTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = context.editorHomeTheme;
    final selected = ref.watch(selectedEditorToolProvider);

    return SizedBox(
      height: 72,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: _tools.length,
        separatorBuilder: (_, _) => const SizedBox(width: 4),
        itemBuilder: (context, index) {
          final spec = _tools[index];
          final isSelected = selected == spec.tool;
          final color =
              isSelected ? home.linkTextColor : home.actionLabelColor;

          return InkWell(
            onTap: () {
              ref.read(selectedEditorToolProvider.notifier).state =
                  isSelected ? null : spec.tool;
              onToolTap(spec.tool, spec.available);
            },
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 64,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(spec.icon, color: color, size: 26),
                  const SizedBox(height: 6),
                  Text(
                    spec.label,
                    style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
