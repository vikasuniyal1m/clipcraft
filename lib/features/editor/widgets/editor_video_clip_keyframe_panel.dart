// Opacity keyframe editor for a selected video clip.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import 'editor_tool_panel_shell.dart';

/// Lets the user set opacity at the current playhead as a keyframe.
class EditorVideoClipKeyframePanel extends StatelessWidget {
  const EditorVideoClipKeyframePanel({
    super.key,
    required this.opacity,
    required this.keyframeCount,
    required this.onOpacityChanged,
    required this.onAddKeyframe,
    required this.onConfirm,
    required this.onBack,
  });

  final double opacity;
  final int keyframeCount;
  final ValueChanged<double> onOpacityChanged;
  final VoidCallback onAddKeyframe;
  final VoidCallback onConfirm;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final pct = (opacity.clamp(0.0, 1.0) * 100).round();

    return EditorToolPanelShell(
      title: 'Keyframe',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 168,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              keyframeCount == 0
                  ? 'Opacity at playhead · $pct%'
                  : '$keyframeCount keyframes · opacity $pct%',
              style: TextStyle(
                color: home.brandTextColor.withValues(alpha: 0.75),
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
            Slider(
              value: opacity.clamp(0.0, 1.0),
              onChanged: onOpacityChanged,
              activeColor: home.linkTextColor,
            ),
            FilledButton.icon(
              onPressed: onAddKeyframe,
              icon: const Icon(Icons.timeline_rounded, size: 18),
              label: const Text('Save keyframe at playhead'),
            ),
          ],
        ),
      ),
    );
  }
}
