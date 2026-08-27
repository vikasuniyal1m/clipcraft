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
    required this.onPitchPreview,
    required this.onPitchCommit,
    required this.onBassPreview,
    required this.onBassCommit,
  });

  final AudioTrack track;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<double> onPitchPreview;
  final ValueChanged<double> onPitchCommit;
  final ValueChanged<double> onBassPreview;
  final ValueChanged<double> onBassCommit;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final pitch = track.pitchSemitones.clamp(-12.0, 12.0).toDouble();
    final bass = track.bassBoost.clamp(0.0, 1.0).toDouble();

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
              title: 'Bass boost',
              value: bass,
              min: 0,
              max: 1,
              color: home.actionPhotoColor,
              formatValue: (v) => '${(v * 100).round()}%',
              onPreview: onBassPreview,
              onCommit: onBassCommit,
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
