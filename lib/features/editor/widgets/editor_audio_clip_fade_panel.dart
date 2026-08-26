// Fade in / fade out duration controls for a selected audio clip.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/audio_track.dart';
import '../utils/timeline_layout.dart';
import 'editor_tool_panel_shell.dart';

/// Fade-in and fade-out sliders.
class EditorAudioClipFadePanel extends StatelessWidget {
  const EditorAudioClipFadePanel({
    super.key,
    required this.track,
    required this.onConfirm,
    required this.onBack,
    required this.onFadeIn,
    required this.onFadeOut,
  });

  final AudioTrack track;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<int> onFadeIn;
  final ValueChanged<int> onFadeOut;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final maxMs = (track.visibleDurationMs / 2).floor().clamp(0, 8000);

    return EditorToolPanelShell(
      title: 'Fade',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 188,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
        child: Column(
          children: [
            _FadeRow(
              label: 'Fade in  ${formatPreciseDurationMs(track.fadeInMs)}',
              value: track.fadeInMs.clamp(0, maxMs).toDouble(),
              max: maxMs.toDouble(),
              color: home.actionVideoColor,
              onChanged: (v) => onFadeIn(v.round()),
            ),
            _FadeRow(
              label: 'Fade out  ${formatPreciseDurationMs(track.fadeOutMs)}',
              value: track.fadeOutMs.clamp(0, maxMs).toDouble(),
              max: maxMs.toDouble(),
              color: home.actionPhotoColor,
              onChanged: (v) => onFadeOut(v.round()),
            ),
          ],
        ),
      ),
    );
  }
}

class _FadeRow extends StatelessWidget {
  const _FadeRow({
    required this.label,
    required this.value,
    required this.max,
    required this.color,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double max;
  final Color color;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final enabled = max > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(
            color: home.brandTextColor,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: color,
            inactiveTrackColor: color.withValues(alpha: 0.22),
            thumbColor: color,
            trackHeight: 3,
            overlayShape: SliderComponentShape.noOverlay,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
          ),
          child: SizedBox(
            height: 28,
            child: Slider(
              value: enabled ? value.clamp(0, max) : 0,
              max: enabled ? max : 1,
              onChanged: enabled ? onChanged : null,
            ),
          ),
        ),
      ],
    );
  }
}
