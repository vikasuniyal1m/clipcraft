// Volume / original-voice options under Audio (InShot-style).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/audio_track.dart';
import 'editor_tool_panel_shell.dart';

/// Inline Volume chrome — original clip volume + music volume + denoise.
class EditorVolumePanel extends StatelessWidget {
  const EditorVolumePanel({
    super.key,
    required this.clipMuted,
    required this.clipVolumePercent,
    required this.musicTrack,
    required this.onConfirm,
    required this.onBack,
    required this.onToggleMute,
    required this.onMusicVolume,
    required this.onDenoise,
  });

  final bool clipMuted;
  final int clipVolumePercent;
  final AudioTrack? musicTrack;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final VoidCallback onToggleMute;
  final ValueChanged<double> onMusicVolume;
  final ValueChanged<bool> onDenoise;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final music = musicTrack;
    final musicVol = ((music?.volume ?? 1) * 100).round();

    return EditorToolPanelShell(
      title: 'Volume',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 168,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: Column(
          children: [
            Row(
              children: [
                Icon(Icons.videocam_outlined, color: home.actionLabelColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Original voice  ${clipMuted ? 0 : clipVolumePercent}%',
                    style: TextStyle(
                      color: home.brandTextColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: clipMuted ? 'Unmute' : 'Mute',
                  onPressed: onToggleMute,
                  icon: Icon(
                    clipMuted
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    color: home.linkTextColor,
                  ),
                ),
              ],
            ),
            if (music != null) ...[
              Row(
                children: [
                  Icon(Icons.music_note_rounded, color: home.actionVideoColor),
                  const SizedBox(width: 8),
                  Text(
                    'Music  $musicVol%',
                    style: TextStyle(
                      color: home.brandTextColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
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
                  value: music.volume.clamp(0.0, 1.0),
                  onChanged: onMusicVolume,
                ),
              ),
            ],
            const Spacer(),
            Material(
              color: home.createCardColor,
              borderRadius: BorderRadius.circular(12),
              child: SwitchListTile.adaptive(
                contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                dense: true,
                title: Text(
                  'Denoise',
                  style: TextStyle(
                    color: home.brandTextColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
                subtitle: Text(
                  'Reduce noise on original voice',
                  style: TextStyle(
                    color: home.actionLabelColor,
                    fontSize: 11,
                  ),
                ),
                value: music?.denoise ?? false,
                activeThumbColor: home.actionIconColor,
                activeTrackColor: home.linkTextColor,
                onChanged: music == null ? null : onDenoise,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
