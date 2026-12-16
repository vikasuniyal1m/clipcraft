// Volume controls for a selected audio clip — gain, mute, denoise, loop.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/audio_track.dart';
import 'editor_tool_panel_shell.dart';

/// Slider, mute, denoise, and loop-to-end for one [AudioTrack].
class EditorAudioClipVolumePanel extends StatefulWidget {
  const EditorAudioClipVolumePanel({
    super.key,
    required this.track,
    required this.onConfirm,
    required this.onBack,
    required this.onVolumePreview,
    required this.onVolumeCommit,
    required this.onToggleMute,
    required this.onDenoise,
    required this.onVoiceEnhance,
    required this.onLoop,
  });

  final AudioTrack track;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<double> onVolumePreview;
  final ValueChanged<double> onVolumeCommit;
  final VoidCallback onToggleMute;
  final ValueChanged<bool> onDenoise;
  final ValueChanged<bool> onVoiceEnhance;
  final ValueChanged<bool> onLoop;

  @override
  State<EditorAudioClipVolumePanel> createState() =>
      _EditorAudioClipVolumePanelState();
}

class _EditorAudioClipVolumePanelState extends State<EditorAudioClipVolumePanel> {
  double? _localVolume;
  bool _dragging = false;

  double get _displayVolume {
    if (_localVolume != null) return _localVolume!.clamp(0.0, 1.0);
    return widget.track.muted ? 0 : widget.track.volume.clamp(0.0, 1.0);
  }

  @override
  void didUpdateWidget(covariant EditorAudioClipVolumePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging &&
        (oldWidget.track.volume != widget.track.volume ||
            oldWidget.track.muted != widget.track.muted)) {
      _localVolume = null;
    }
  }

  void _onChanged(double value) {
    final v = value.clamp(0.0, 1.0);
    setState(() {
      _dragging = true;
      _localVolume = v;
    });
    widget.onVolumePreview(v);
  }

  void _onEnd(double value) {
    final v = value.clamp(0.0, 1.0);
    setState(() {
      _dragging = false;
      _localVolume = v;
    });
    widget.onVolumeCommit(v);
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final percent = (_displayVolume * 100).round();
    final isVoice = widget.track.lane == 1;

    return EditorToolPanelShell(
      title: isVoice ? 'Voice volume' : 'Volume',
      onBack: widget.onBack,
      onConfirm: widget.onConfirm,
      height: 320,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: SingleChildScrollView(
          child: Column(
            children: [
              Row(
                children: [
                  Icon(
                    isVoice ? Icons.mic_rounded : Icons.music_note_rounded,
                    color: home.actionVideoColor,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$percent%',
                      style: TextStyle(
                        color: home.brandTextColor,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: widget.track.muted ? 'Unmute' : 'Mute',
                    onPressed: widget.onToggleMute,
                    icon: Icon(
                      widget.track.muted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      color: home.linkTextColor,
                    ),
                  ),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: home.actionVideoColor,
                  inactiveTrackColor:
                      home.actionVideoColor.withValues(alpha: 0.22),
                  thumbColor: home.actionVideoColor,
                  trackHeight: 3,
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                ),
                child: Slider(
                  value: _displayVolume,
                  onChanged: _onChanged,
                  onChangeEnd: _onEnd,
                ),
              ),
              _ToggleRow(
                title: 'Voice Enhance',
                subtitle: 'Clearer speech — EQ, denoise, loudness',
                value: widget.track.voiceEnhance,
                onChanged: widget.onVoiceEnhance,
              ),
              const SizedBox(height: 6),
              _ToggleRow(
                title: 'Denoise',
                subtitle: widget.track.voiceEnhance
                    ? 'Off while Voice Enhance is on'
                    : isVoice
                        ? 'Clear hums on this voice clip'
                        : 'Clear hums on this clip',
                value: widget.track.denoise,
                onChanged:
                    widget.track.voiceEnhance ? null : widget.onDenoise,
              ),
              const SizedBox(height: 6),
              _ToggleRow(
                title: 'Loop to video end',
                subtitle: 'Repeat this clip until the video finishes',
                value: widget.track.loop,
                onChanged: widget.onLoop,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return Material(
      color: home.createCardColor,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: home.brandTextColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: home.actionLabelColor,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            Switch.adaptive(
              value: value,
              activeThumbColor: home.actionIconColor,
              activeTrackColor: home.linkTextColor,
              onChanged: onChanged,
            ),
          ],
        ),
      ),
    );
  }
}
