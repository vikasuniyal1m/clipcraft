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
    required this.onFadeInPreview,
    required this.onFadeInCommit,
    required this.onFadeOutPreview,
    required this.onFadeOutCommit,
  });

  final AudioTrack track;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<int> onFadeInPreview;
  final ValueChanged<int> onFadeInCommit;
  final ValueChanged<int> onFadeOutPreview;
  final ValueChanged<int> onFadeOutCommit;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final maxMs = (track.visibleDurationMs / 2).floor().clamp(0, 8000);

    return EditorToolPanelShell(
      title: 'Fade',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 188,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _FadeRow(
              title: 'Fade in',
              valueMs: track.fadeInMs,
              maxMs: maxMs,
              color: home.actionVideoColor,
              onPreview: onFadeInPreview,
              onCommit: onFadeInCommit,
            ),
            _FadeRow(
              title: 'Fade out',
              valueMs: track.fadeOutMs,
              maxMs: maxMs,
              color: home.actionPhotoColor,
              onPreview: onFadeOutPreview,
              onCommit: onFadeOutCommit,
            ),
          ],
        ),
      ),
    );
  }
}

class _FadeRow extends StatefulWidget {
  const _FadeRow({
    required this.title,
    required this.valueMs,
    required this.maxMs,
    required this.color,
    required this.onPreview,
    required this.onCommit,
  });

  final String title;
  final int valueMs;
  final int maxMs;
  final Color color;
  final ValueChanged<int> onPreview;
  final ValueChanged<int> onCommit;

  @override
  State<_FadeRow> createState() => _FadeRowState();
}

class _FadeRowState extends State<_FadeRow> {
  int? _localMs;
  bool _dragging = false;

  int get _displayMs => _localMs ?? widget.valueMs;

  @override
  void didUpdateWidget(covariant _FadeRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_dragging && oldWidget.valueMs != widget.valueMs) {
      _localMs = null;
    }
  }

  void _onChanged(double value) {
    final ms = value.round();
    setState(() {
      _dragging = true;
      _localMs = ms;
    });
    widget.onPreview(ms);
  }

  void _onEnd(double value) {
    final ms = value.round();
    setState(() {
      _dragging = false;
      _localMs = ms;
    });
    widget.onCommit(ms);
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final maxMs = widget.maxMs;
    final enabled = maxMs > 0;
    final display = _displayMs.clamp(0, maxMs);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${widget.title}  ${formatPreciseDurationMs(display)}',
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
          child: SizedBox(
            height: 32,
            child: Slider(
              value: enabled ? display.toDouble() : 0,
              max: enabled ? maxMs.toDouble() : 1,
              onChanged: enabled ? _onChanged : null,
              onChangeEnd: enabled ? _onEnd : null,
            ),
          ),
        ),
      ],
    );
  }
}
