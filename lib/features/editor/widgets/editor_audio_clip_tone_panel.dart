// Independent pitch + bass boost for a selected audio clip.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/audio_track.dart';
import 'editor_tool_panel_shell.dart';

/// Pitch (semitones) and bass boost — separate from speed.
class EditorAudioClipTonePanel extends StatelessWidget {
  const EditorAudioClipTonePanel({
    super.key,
    required this.track,
    required this.onConfirm,
    required this.onBack,
    required this.onPitch,
    required this.onBass,
  });

  final AudioTrack track;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<double> onPitch;
  final ValueChanged<double> onBass;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final pitch = track.pitchSemitones.clamp(-12.0, 12.0).toDouble();
    final bass = track.bassBoost.clamp(0.0, 1.0).toDouble();
    final pitchLabel = pitch >= 0
        ? '+${pitch.toStringAsFixed(1)} st'
        : '${pitch.toStringAsFixed(1)} st';

    return EditorToolPanelShell(
      title: 'Tone',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 196,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Column(
          children: [
            _LabeledSlider(
              label: 'Pitch  $pitchLabel',
              value: pitch,
              min: -12,
              max: 12,
              color: home.actionVideoColor,
              onChanged: onPitch,
            ),
            _LabeledSlider(
              label: 'Bass boost  ${(bass * 100).round()}%',
              value: bass,
              min: 0,
              max: 1,
              color: home.actionPhotoColor,
              onChanged: onBass,
            ),
          ],
        ),
      ),
    );
  }
}

class _LabeledSlider extends StatelessWidget {
  const _LabeledSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.color,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final Color color;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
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
          ),
          child: Slider(
            value: value,
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}
