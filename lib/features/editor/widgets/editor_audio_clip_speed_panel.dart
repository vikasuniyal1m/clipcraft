// Speed presets for a selected audio clip.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../utils/timeline_layout.dart';
import 'editor_tool_panel_shell.dart';

/// 0.5x … 2x chips.
class EditorAudioClipSpeedPanel extends StatelessWidget {
  const EditorAudioClipSpeedPanel({
    super.key,
    required this.speed,
    required this.onConfirm,
    required this.onBack,
    required this.onSpeed,
  });

  final double speed;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<double> onSpeed;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return EditorToolPanelShell(
      title: 'Speed',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 128,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
        child: Row(
          children: [
            for (final preset in audioSpeedPresets)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: _SpeedChip(
                    label: _label(preset),
                    selected: (speed - preset).abs() < 0.01,
                    color: home.linkTextColor,
                    textColor: home.brandTextColor,
                    onTap: () => onSpeed(preset),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _label(double value) {
    if (value == value.roundToDouble()) {
      return '${value.toStringAsFixed(0)}x';
    }
    return '${value}x';
  }
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({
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
          padding: const EdgeInsets.symmetric(vertical: 12),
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
