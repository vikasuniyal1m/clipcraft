// Chroma key (background removal) controls for a clip or a PIP overlay.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/chroma_key_state.dart';
import 'editor_tool_panel_shell.dart';

/// Colour-key panel: pick the colour to remove, then soften the edge.
///
/// Dragging a slider reports continuously through [onChanged] so the caller can
/// keep a draft, and [onCommitted] fires once on release for the persisting
/// write — the same split the other editor sliders use.
class EditorChromaPanel extends StatelessWidget {
  const EditorChromaPanel({
    super.key,
    required this.value,
    required this.onChanged,
    required this.onCommitted,
    required this.onBack,
    required this.onConfirm,
    this.title = 'Cutout',
    this.showFillColor = false,
  });

  /// Current (possibly mid-drag) state.
  final ChromaKeyState value;

  final ValueChanged<ChromaKeyState> onChanged;

  /// Called once the user settles on a value.
  final ValueChanged<ChromaKeyState> onCommitted;

  final VoidCallback onBack;
  final VoidCallback onConfirm;
  final String title;

  /// Main clips cannot stay transparent, so they also choose a fill colour.
  final bool showFillColor;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final on = value.enabled;

    return EditorToolPanelShell(
      title: title,
      onBack: onBack,
      onConfirm: onConfirm,
      height: 188,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Remove background',
                  style: TextStyle(
                    color: home.brandTextColor,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                ),
                const Spacer(),
                Switch(
                  value: on,
                  onChanged: (next) =>
                      onCommitted(value.copyWith(enabled: next)),
                ),
              ],
            ),
            Opacity(
              opacity: on ? 1 : 0.4,
              child: IgnorePointer(
                ignoring: !on,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _SwatchRow(
                      label: 'Key colour',
                      selected: value.keyColor,
                      swatches: kChromaKeyPresets,
                      onPick: (color) =>
                          onCommitted(value.copyWith(keyColor: color)),
                    ),
                    _ChromaSlider(
                      label: 'Strength',
                      value: value.similarity,
                      min: 0.01,
                      max: 1.0,
                      onChanged: (v) =>
                          onChanged(value.copyWith(similarity: v)),
                      onCommitted: (v) =>
                          onCommitted(value.copyWith(similarity: v)),
                    ),
                    _ChromaSlider(
                      label: 'Edge',
                      value: value.blend,
                      min: 0.0,
                      max: 1.0,
                      onChanged: (v) => onChanged(value.copyWith(blend: v)),
                      onCommitted: (v) =>
                          onCommitted(value.copyWith(blend: v)),
                    ),
                    if (showFillColor)
                      _SwatchRow(
                        label: 'Fill',
                        selected: value.fillColor,
                        swatches: kChromaFillPresets,
                        onPick: (color) => onCommitted(
                          value.copyWith(
                            fillColor: color,
                            fill: ChromaFill.color,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Applied when you export.',
                style: TextStyle(
                  color: home.actionLabelColor.withValues(alpha: 0.7),
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Fill colours offered for a main clip's keyed-out pixels.
const List<({String label, int color})> kChromaFillPresets = [
  (label: 'Black', color: 0xFF000000),
  (label: 'White', color: 0xFFFFFFFF),
  (label: 'Grey', color: 0xFF6B7280),
  (label: 'Green', color: kDefaultChromaKeyColor),
];

class _SwatchRow extends StatelessWidget {
  const _SwatchRow({
    required this.label,
    required this.selected,
    required this.swatches,
    required this.onPick,
  });

  final String label;
  final int selected;
  final List<({String label, int color})> swatches;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Text(
              label,
              style: TextStyle(
                color: home.actionLabelColor,
                fontSize: 11,
              ),
            ),
          ),
          for (final swatch in swatches)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Semantics(
                label: swatch.label,
                selected: swatch.color == selected,
                child: GestureDetector(
                  onTap: () => onPick(swatch.color),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: Color(swatch.color),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: swatch.color == selected
                            ? home.linkTextColor
                            : home.cardShadowColor.withValues(alpha: 0.5),
                        width: swatch.color == selected ? 2.5 : 1,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ChromaSlider extends StatelessWidget {
  const _ChromaSlider({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.onCommitted,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onCommitted;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return Row(
      children: [
        SizedBox(
          width: 64,
          child: Text(
            label,
            style: TextStyle(color: home.actionLabelColor, fontSize: 11),
          ),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
            onChangeEnd: onCommitted,
          ),
        ),
        SizedBox(
          width: 34,
          child: Text(
            '${(value * 100).round()}',
            textAlign: TextAlign.right,
            style: TextStyle(color: home.brandTextColor, fontSize: 11),
          ),
        ),
      ],
    );
  }
}
