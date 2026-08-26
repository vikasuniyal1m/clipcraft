// Volume controls for a selected audio clip — gain, mute, denoise, loop.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/audio_track.dart';
import 'editor_tool_panel_shell.dart';

/// Slider, mute, denoise, and loop-to-end for one [AudioTrack].
class EditorAudioClipVolumePanel extends StatelessWidget {
  const EditorAudioClipVolumePanel({
    super.key,
    required this.track,
    required this.onConfirm,
    required this.onBack,
    required this.onVolume,
    required this.onToggleMute,
    required this.onDenoise,
    required this.onLoop,
  });

  final AudioTrack track;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<double> onVolume;
  final VoidCallback onToggleMute;
  final ValueChanged<bool> onDenoise;
  final ValueChanged<bool> onLoop;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final percent = track.muted ? 0 : (track.volume * 100).round();
    final isVoice = track.lane == 1;

    return EditorToolPanelShell(
      title: isVoice ? 'Voice volume' : 'Volume',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 268,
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
                    tooltip: track.muted ? 'Unmute' : 'Mute',
                    onPressed: onToggleMute,
                    icon: Icon(
                      track.muted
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
                ),
                child: Slider(
                  value: track.muted ? 0 : track.volume.clamp(0.0, 1.0),
                  onChanged: onVolume,
                ),
              ),
              _ToggleRow(
                title: 'Denoise',
                subtitle: isVoice
                    ? 'Clear hums on this voice clip'
                    : 'Clear hums on this clip',
                value: track.denoise,
                onChanged: onDenoise,
              ),
              const SizedBox(height: 6),
              _ToggleRow(
                title: 'Loop to video end',
                subtitle: 'Repeat this clip until the video finishes',
                value: track.loop,
                onChanged: onLoop,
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
  final ValueChanged<bool> onChanged;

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
