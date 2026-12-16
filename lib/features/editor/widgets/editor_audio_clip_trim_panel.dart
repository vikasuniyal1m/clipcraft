// Trim chrome: duration readout (handles live on the timeline).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/audio_track.dart';
import '../utils/timeline_layout.dart';
import 'editor_tool_panel_shell.dart';

/// Duration display while trimming an audio clip.
class EditorAudioClipTrimPanel extends StatelessWidget {
  const EditorAudioClipTrimPanel({
    super.key,
    required this.track,
    required this.onConfirm,
    required this.onBack,
  });

  final AudioTrack track;
  final VoidCallback onConfirm;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return EditorToolPanelShell(
      title: 'Trim',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 120,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              formatPreciseDurationMs(track.visibleDurationMs),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: home.brandTextColor,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Drag the start and end handles on the timeline',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: home.actionLabelColor,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
