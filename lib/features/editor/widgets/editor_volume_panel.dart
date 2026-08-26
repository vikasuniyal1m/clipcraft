// Volume / original-voice options under Audio (InShot-style).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/audio_track.dart';
import 'editor_tool_panel_shell.dart';

/// Inline Volume chrome — original clip volume + music volume + denoise.
class EditorVolumePanel extends StatelessWidget {
  const EditorVolumePanel({
    super.key,
    required this.originalMuted,
    required this.originalVolume,
    required this.originalDenoise,
    required this.musicTrack,
    required this.onConfirm,
    required this.onBack,
    required this.onToggleOriginalMute,
    required this.onOriginalVolume,
    required this.onMusicVolume,
    required this.onDenoise,
    this.autoDuckMusic = true,
    this.onAutoDuck,
  });

  final bool originalMuted;
  final double originalVolume;
  final bool originalDenoise;
  final AudioTrack? musicTrack;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final VoidCallback onToggleOriginalMute;
  final ValueChanged<double> onOriginalVolume;
  final ValueChanged<double> onMusicVolume;
  final ValueChanged<bool> onDenoise;
  final bool autoDuckMusic;
  final ValueChanged<bool>? onAutoDuck;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final music = musicTrack;
    final originalGain = originalMuted ? 0.0 : originalVolume.clamp(0.0, 1.0);
    final originalPercent = (originalGain * 100).round();
    final musicVol = ((music?.volume ?? 1) * 100).round();

    return EditorToolPanelShell(
      title: 'Volume',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 292,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _TrackHeader(
                icon: Icons.videocam_outlined,
                iconColor: home.actionLabelColor,
                label: 'Track 1  Original  $originalPercent%',
                trailing: IconButton(
                  tooltip:
                      originalMuted ? 'Unmute original' : 'Mute original',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: onToggleOriginalMute,
                  icon: Icon(
                    originalMuted
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    color: home.linkTextColor,
                    size: 22,
                  ),
                ),
              ),
              _CompactSlider(
                value: originalGain,
                color: home.actionLabelColor,
                onChanged: onOriginalVolume,
              ),
              _TrackHeader(
                icon: Icons.music_note_rounded,
                iconColor: home.actionVideoColor,
                label: music == null
                    ? 'Track 2  Music  —'
                    : 'Track 2  Music  $musicVol%',
              ),
              _CompactSlider(
                value: music == null ? 0 : music.volume.clamp(0.0, 1.0),
                color: home.actionVideoColor,
                onChanged: music == null ? null : onMusicVolume,
              ),
              const SizedBox(height: 4),
              Material(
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
                              'Denoise',
                              style: TextStyle(
                                color: home.brandTextColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              'Clear hums on original video audio',
                              style: TextStyle(
                                color: home.actionLabelColor,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch.adaptive(
                        value: originalDenoise,
                        activeThumbColor: home.actionIconColor,
                        activeTrackColor: home.linkTextColor,
                        onChanged: onDenoise,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Material(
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
                              'Duck music under voice',
                              style: TextStyle(
                                color: home.brandTextColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              'Music dips automatically while VO plays',
                              style: TextStyle(
                                color: home.actionLabelColor,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Switch.adaptive(
                        value: autoDuckMusic,
                        activeThumbColor: home.actionIconColor,
                        activeTrackColor: home.linkTextColor,
                        onChanged: onAutoDuck,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactSlider extends StatelessWidget {
  const _CompactSlider({
    required this.value,
    required this.color,
    required this.onChanged,
  });

  final double value;
  final Color color;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        activeTrackColor: color,
        inactiveTrackColor: color.withValues(alpha: 0.22),
        thumbColor: color,
        trackHeight: 3,
        overlayShape: SliderComponentShape.noOverlay,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        trackShape: const RoundedRectSliderTrackShape(),
      ),
      child: SizedBox(
        height: 28,
        child: Slider(
          value: value,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _TrackHeader extends StatelessWidget {
  const _TrackHeader({
    required this.icon,
    required this.iconColor,
    required this.label,
    this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          Icon(icon, color: iconColor, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: home.brandTextColor,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
