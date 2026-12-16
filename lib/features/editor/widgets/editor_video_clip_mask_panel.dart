// Clip shape-mask panel (InShot-style).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/clip_mask.dart';
import 'editor_tool_action_tile.dart';
import 'editor_tool_panel_shell.dart';

/// Shape picker: None · Linear · Double · Rect · Circle · Oval · Heart · Star.
class EditorVideoClipMaskPanel extends StatelessWidget {
  const EditorVideoClipMaskPanel({
    super.key,
    required this.shape,
    required this.onChanged,
    required this.onConfirm,
    required this.onBack,
  });

  final ClipMaskShape shape;
  final ValueChanged<ClipMaskShape> onChanged;
  final VoidCallback onConfirm;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return EditorToolPanelShell(
      title: 'Mask',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 168,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
        child: Column(
          children: [
            Text(
              shape.label,
              style: TextStyle(
                color: home.brandTextColor.withValues(alpha: 0.7),
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: ClipMaskShape.values.length,
                separatorBuilder: (_, _) => const SizedBox(width: 2),
                itemBuilder: (context, index) {
                  final option = ClipMaskShape.values[index];
                  return SizedBox(
                    width: 72,
                    child: EditorToolActionTile(
                      label: option.label,
                      icon: switch (option) {
                        ClipMaskShape.none => Icons.do_not_disturb_alt_outlined,
                        ClipMaskShape.linear => Icons.view_column_outlined,
                        ClipMaskShape.doubleLinear => Icons.view_week_outlined,
                        ClipMaskShape.rect => Icons.crop_square_rounded,
                        ClipMaskShape.circle => Icons.circle_outlined,
                        ClipMaskShape.oval => Icons.panorama_fish_eye,
                        ClipMaskShape.heart => Icons.favorite_border_rounded,
                        ClipMaskShape.star => Icons.star_border_rounded,
                      },
                      color: home.actionVideoColor,
                      iconSize: 36,
                      showAddBadge: false,
                      selected: shape == option,
                      onTap: () => onChanged(option),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
