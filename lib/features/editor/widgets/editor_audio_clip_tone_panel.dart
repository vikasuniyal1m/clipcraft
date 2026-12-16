// Independent pitch + bass boost for a selected audio clip.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/audio_track.dart';
import 'editor_tool_panel_shell.dart';

/// One-tap voice-changer preset: sets pitch + (optionally) an extra FX.
class VoicePreset {
  const VoicePreset(this.id, this.label, this.pitchSemitones);

  final String id;
  final String label;
  final double pitchSemitones;
}

/// Voice-changer presets shown as chips above the raw sliders.
const kVoicePresets = <VoicePreset>[
  VoicePreset('none', 'Normal', 0),
  VoicePreset('chipmunk', 'Chipmunk', 7),
  VoicePreset('deep', 'Deep', -6),
  VoicePreset('robot', 'Robot', -2),
  VoicePreset('echo', 'Echo', 0),
];

/// Pitch (semitones), bass boost, and voice-changer presets — separate from
/// speed.
class EditorAudioClipTonePanel extends StatelessWidget {
  const EditorAudioClipTonePanel({
    super.key,
    required this.track,
    required this.onConfirm,
    required this.onBack,
    required this.onPitchPreview,
    required this.onPitchCommit,
    required this.onBassPreview,
    required this.onBassCommit,
    required this.onMidPreview,
    required this.onMidCommit,
    required this.onTreblePreview,
    required this.onTrebleCommit,
    required this.onLoudness,
    required this.onVoicePreset,
  });

  final AudioTrack track;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<double> onPitchPreview;
  final ValueChanged<double> onPitchCommit;
  final ValueChanged<double> onBassPreview;
  final ValueChanged<double> onBassCommit;
  final ValueChanged<double> onMidPreview;
  final ValueChanged<double> onMidCommit;
  final ValueChanged<double> onTreblePreview;
  final ValueChanged<double> onTrebleCommit;
  final ValueChanged<bool> onLoudness;

  /// Called with the tapped preset — applies both pitch and voice FX.
  final ValueChanged<VoicePreset> onVoicePreset;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final pitch = track.pitchSemitones.clamp(-12.0, 12.0).toDouble();
    final bass = track.bassBoost.clamp(0.0, 1.0).toDouble();
    final mid = track.midBoost.clamp(0.0, 1.0).toDouble();
    final treble = track.trebleBoost.clamp(0.0, 1.0).toDouble();

    return EditorToolPanelShell(
      title: 'Tone / EQ',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 340,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: kVoicePresets.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final preset = kVoicePresets[index];
                  final selected = preset.id == track.voiceEffect;
                  return ChoiceChip(
                    label: Text(preset.label),
                    selected: selected,
                    onSelected: (_) => onVoicePreset(preset),
                    selectedColor: home.actionVideoColor,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : home.brandTextColor,
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 10),
            _LabeledSlider(
              title: 'Pitch',
              value: pitch,
              min: -12,
              max: 12,
              color: home.actionVideoColor,
              formatValue: (v) => v >= 0
                  ? '+${v.toStringAsFixed(1)} st'
                  : '${v.toStringAsFixed(1)} st',
              onPreview: onPitchPreview,
              onCommit: onPitchCommit,
            ),
            _LabeledSlider(
              title: 'Bass',
              value: bass,
              min: 0,
              max: 1,
              color: home.actionPhotoColor,
              formatValue: (v) => '${(v * 100).round()}%',
              onPreview: onBassPreview,
              onCommit: onBassCommit,
            ),
            _LabeledSlider(
              title: 'Mid',
              value: mid,
              min: 0,
              max: 1,
              color: home.actionCollageColor,
              formatValue: (v) => '${(v * 100).round()}%',
              onPreview: onMidPreview,
              onCommit: onMidCommit,
            ),
            _LabeledSlider(
              title: 'Treble',
              value: treble,
              min: 0,
              max: 1,
              color: home.linkTextColor,
              formatValue: (v) => '${(v * 100).round()}%',
              onPreview: onTreblePreview,
              onCommit: onTrebleCommit,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                'Loudness normalize',
                style: TextStyle(
                  color: home.brandTextColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              subtitle: Text(
                track.voiceEnhance
                    ? 'Included in Voice Enhance'
                    : 'Even volume across the clip',
                style: TextStyle(
                  color: home.actionLabelColor,
                  fontSize: 11,
                ),
              ),
              value: track.loudnessNormalize || track.voiceEnhance,
              onChanged: track.voiceEnhance ? null : onLoudness,
            ),
          ],
        ),
      ),
    );
  }
}

class _LabeledSlider extends StatefulWidget {
  const _LabeledSlider({
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.color,
    required this.formatValue,
    required this.onPreview,
    required this.onCommit,
  });

  final String title;
  final double value;
  final double min;
  final double max;
  final Color color;
  final String Function(double value) formatValue;
  final ValueChanged<double> onPreview;
  final ValueChanged<double> onCommit;

  @override
  State<_LabeledSlider> createState() => _LabeledSliderState();
}

class _LabeledSliderState extends State<_LabeledSlider> {
  double? _localValue;
  bool _dragging = false;

  double get _displayValue => (_localValue ?? widget.value).clamp(widget.min, widget.max);

  @override
  void didUpdateWidget(covariant _LabeledSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && oldWidget.value != widget.value) {
      _localValue = null;
    }
  }

  void _onChanged(double value) {
    setState(() {
      _dragging = true;
      _localValue = value.clamp(widget.min, widget.max);
    });
    widget.onPreview(_displayValue);
  }

  void _onEnd(double value) {
    final v = value.clamp(widget.min, widget.max);
    setState(() {
      _dragging = false;
      _localValue = v;
    });
    widget.onCommit(v);
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final display = _displayValue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${widget.title}  ${widget.formatValue(display)}',
          style: TextStyle(
            color: home.brandTextColor,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: widget.color,
            inactiveTrackColor: widget.color.withValues(alpha: 0.22),
            thumbColor: widget.color,
            trackHeight: 3,
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
          ),
          child: Slider(
            value: display,
            min: widget.min,
            max: widget.max,
            onChanged: _onChanged,
            onChangeEnd: _onEnd,
          ),
        ),
      ],
    );
  }
}
