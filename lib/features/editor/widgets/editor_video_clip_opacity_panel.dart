// Clip opacity panel — InShot-style single 0–100% slider.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import 'editor_tool_panel_shell.dart';

/// Sets static [VideoClip.opacity] for the selected clip.
class EditorVideoClipOpacityPanel extends StatelessWidget {
  const EditorVideoClipOpacityPanel({
    super.key,
    required this.opacity,
    required this.onChanged,
    required this.onConfirm,
    required this.onBack,
  });

  final double opacity;
  final ValueChanged<double> onChanged;
  final VoidCallback onConfirm;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final pct = (opacity.clamp(0.0, 1.0) * 100).round();

    return EditorToolPanelShell(
      title: 'Opacity',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 132,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.grid_on_rounded,
                  size: 18,
                  color: home.brandTextColor.withValues(alpha: 0.55),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '$pct%',
                    style: TextStyle(
                      color: home.brandTextColor.withValues(alpha: 0.8),
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
            Slider(
              value: opacity.clamp(0.0, 1.0),
              onChanged: onChanged,
              activeColor: home.linkTextColor,
            ),
          ],
        ),
      ),
    );
  }
}
