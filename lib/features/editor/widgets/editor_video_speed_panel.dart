// Video clip speed presets (0.25×…4×) + named speed curves.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/video_clip.dart';
import '../utils/speed_curve.dart';
import 'editor_tool_panel_shell.dart';

/// Speed dock for the selected video clip.
class EditorVideoSpeedPanel extends StatelessWidget {
  const EditorVideoSpeedPanel({
    super.key,
    required this.clip,
    required this.onConfirm,
    required this.onBack,
    required this.onChanged,
  });

  final VideoClip clip;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final void Function({
    double? speed,
    String? speedCurve,
    double? speedCurveMid,
  }) onChanged;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final accent = home.linkTextColor;
    final text = home.brandTextColor;
    final showCustom = clip.speedCurve == SpeedCurveId.custom;

    return EditorToolPanelShell(
      title: 'Speed',
      onBack: onBack,
      onConfirm: onConfirm,
      height: showCustom ? 268 : 228,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 2, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Playback',
              style: TextStyle(
                color: text.withValues(alpha: 0.72),
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: videoSpeedPresets.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final preset = videoSpeedPresets[index];
                  final selected = (clip.speed - preset).abs() < 0.01;
                  return _Chip(
                    label: _speedLabel(preset),
                    selected: selected,
                    color: accent,
                    textColor: text,
                    onTap: () => onChanged(speed: preset),
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Speed curve',
              style: TextStyle(
                color: text.withValues(alpha: 0.72),
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 44,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: speedCurveCatalog.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (context, index) {
                  final spec = speedCurveCatalog[index];
                  final selected = clip.speedCurve == spec.id;
                  return _Chip(
                    label: spec.label,
                    selected: selected,
                    color: accent,
                    textColor: text,
                    onTap: () => onChanged(speedCurve: spec.id),
                  );
                },
              ),
            ),
            if (showCustom) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Text(
                    'Mid peak',
                    style: TextStyle(
                      color: text.withValues(alpha: 0.72),
                      fontWeight: FontWeight.w600,
                      fontSize: 12,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    clip.speedCurveMid.toStringAsFixed(2),
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                ),
                child: Slider(
                  value: clip.speedCurveMid.clamp(0.25, 1.6),
                  min: 0.25,
                  max: 1.6,
                  onChanged: (v) => onChanged(speedCurveMid: v),
                ),
              ),
            ] else
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _curveHint(clip.speedCurve),
                  style: TextStyle(
                    color: text.withValues(alpha: 0.55),
                    fontSize: 11,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _curveHint(String id) {
    for (final spec in speedCurveCatalog) {
      if (spec.id == id) return spec.hint;
    }
    return 'Constant speed';
  }

  String _speedLabel(double value) {
    if (value == value.roundToDouble()) {
      return '${value.toStringAsFixed(0)}×';
    }
    return '$value×';
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.color,
    required this.textColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? color.withValues(alpha: 0.2) : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? color : color.withValues(alpha: 0.28),
              width: selected ? 2 : 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? color : textColor,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}
