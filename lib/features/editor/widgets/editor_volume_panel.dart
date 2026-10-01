// Volume / original-voice options under Audio (InShot-style).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/audio_track.dart';
import 'editor_tool_panel_shell.dart';

/// Inline Volume chrome — original clip volume + music volume + denoise.
class EditorVolumePanel extends StatefulWidget {
  const EditorVolumePanel({
    super.key,
    required this.originalMuted,
    required this.originalVolume,
    required this.originalDenoise,
    required this.musicTrack,
    required this.onConfirm,
    required this.onBack,
    required this.onToggleOriginalMute,
    required this.onOriginalVolumePreview,
    required this.onOriginalVolumeCommit,
    required this.onMusicVolumePreview,
    required this.onMusicVolumeCommit,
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
  final ValueChanged<double> onOriginalVolumePreview;
  final ValueChanged<double> onOriginalVolumeCommit;
  final ValueChanged<double> onMusicVolumePreview;
  final ValueChanged<double> onMusicVolumeCommit;
  final ValueChanged<bool> onDenoise;
  final bool autoDuckMusic;
  final ValueChanged<bool>? onAutoDuck;

  @override
  State<EditorVolumePanel> createState() => _EditorVolumePanelState();
}

class _EditorVolumePanelState extends State<EditorVolumePanel> {
  double? _localOriginal;
  double? _localMusic;
  bool _draggingOriginal = false;
  bool _draggingMusic = false;

  double get _originalGain {
    if (_localOriginal != null) return _localOriginal!.clamp(0.0, 1.0);
    return widget.originalMuted ? 0.0 : widget.originalVolume.clamp(0.0, 1.0);
  }

  double get _musicGain {
    if (_localMusic != null) return _localMusic!.clamp(0.0, 1.0);
    final music = widget.musicTrack;
    if (music == null) return 0;
    return music.volume.clamp(0.0, 1.0);
  }

  @override
  void didUpdateWidget(covariant EditorVolumePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_draggingOriginal &&
        (oldWidget.originalVolume != widget.originalVolume ||
            oldWidget.originalMuted != widget.originalMuted)) {
      _localOriginal = null;
    }
    if (!_draggingMusic) {
      final oldMusic = oldWidget.musicTrack;
      final newMusic = widget.musicTrack;
      if (oldMusic?.id != newMusic?.id ||
          oldMusic?.volume != newMusic?.volume) {
        _localMusic = null;
      }
    }
  }

  void _onOriginalChanged(double value) {
    final v = value.clamp(0.0, 1.0);
    setState(() {
      _draggingOriginal = true;
      _localOriginal = v;
    });
    widget.onOriginalVolumePreview(v);
  }

  void _onOriginalEnd(double value) {
    final v = value.clamp(0.0, 1.0);
    setState(() {
      _draggingOriginal = false;
      _localOriginal = v;
    });
    widget.onOriginalVolumeCommit(v);
  }

  void _onMusicChanged(double value) {
    if (widget.musicTrack == null) return;
    final v = value.clamp(0.0, 1.0);
    setState(() {
      _draggingMusic = true;
      _localMusic = v;
    });
    widget.onMusicVolumePreview(v);
  }

  void _onMusicEnd(double value) {
    if (widget.musicTrack == null) return;
    final v = value.clamp(0.0, 1.0);
    setState(() {
      _draggingMusic = false;
      _localMusic = v;
    });
    widget.onMusicVolumeCommit(v);
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final music = widget.musicTrack;
    final originalPercent = (_originalGain * 100).round();
    final musicVol = (_musicGain * 100).round();

    return EditorToolPanelShell(
      title: 'Volume',
      onBack: widget.onBack,
      onConfirm: widget.onConfirm,
      height: 260,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _TrackHeader(
                icon: Icons.videocam_outlined,
                iconColor: home.actionLabelColor,
                label: 'Track 1  Original  $originalPercent%',
                trailing: IconButton(
                  tooltip:
                      widget.originalMuted ? 'Unmute original' : 'Mute original',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  padding: EdgeInsets.zero,
                  onPressed: widget.onToggleOriginalMute,
                  icon: Icon(
                    widget.originalMuted
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                    color: home.linkTextColor,
                    size: 22,
                  ),
                ),
              ),
              _CompactSlider(
                value: _originalGain,
                color: home.actionLabelColor,
                onChanged: _onOriginalChanged,
                onChangeEnd: _onOriginalEnd,
              ),
              _TrackHeader(
                icon: Icons.music_note_rounded,
                iconColor: home.actionVideoColor,
                label: music == null
                    ? 'Track 2  Music  —'
                    : 'Track 2  Music  $musicVol%',
              ),
              _CompactSlider(
                value: _musicGain,
                color: home.actionVideoColor,
                onChanged: music == null ? null : _onMusicChanged,
                onChangeEnd: music == null ? null : _onMusicEnd,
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
                        value: widget.originalDenoise,
                        activeThumbColor: home.actionIconColor,
                        activeTrackColor: home.linkTextColor,
                        onChanged: widget.onDenoise,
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
                        value: widget.autoDuckMusic,
                        activeThumbColor: home.actionIconColor,
                        activeTrackColor: home.linkTextColor,
                        onChanged: widget.onAutoDuck,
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
    this.onChangeEnd,
  });

  final double value;
  final Color color;
  final ValueChanged<double>? onChanged;
  final ValueChanged<double>? onChangeEnd;

  @override
  Widget build(BuildContext context) {
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        activeTrackColor: color,
        inactiveTrackColor: color.withValues(alpha: 0.22),
        thumbColor: color,
        trackHeight: 3,
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        trackShape: const RoundedRectSliderTrackShape(),
      ),
      child: SizedBox(
        height: 32,
        child: Slider(
          value: value,
          onChanged: onChanged,
          onChangeEnd: onChangeEnd,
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
