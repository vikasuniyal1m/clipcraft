// Text transform panel — compact position / scale / rotation controls.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/text_layer.dart';
import 'editor_tool_panel_shell.dart';

/// Transform controls for a selected [TextLayer].
class EditorTextTransformPanel extends StatelessWidget {
  const EditorTextTransformPanel({
    super.key,
    required this.layer,
    required this.onConfirm,
    required this.onBack,
    required this.onX,
    required this.onY,
    required this.onScale,
    required this.onRotation,
    required this.onOpacity,
  });

  final TextLayer layer;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<double> onX;
  final ValueChanged<double> onY;
  final ValueChanged<double> onScale;
  final ValueChanged<int> onRotation;
  final ValueChanged<double> onOpacity;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final sliderTheme = SliderTheme.of(context).copyWith(
      activeTrackColor: home.actionVideoColor,
      inactiveTrackColor: home.actionVideoColor.withValues(alpha: 0.22),
      thumbColor: home.actionVideoColor,
      trackHeight: 2.5,
    );

    return EditorToolPanelShell(
      title: 'Transform',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 176,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: Column(
          children: [
            _sliderRow(
              label: 'X',
              valueLabel: layer.x.toStringAsFixed(2),
              child: SliderTheme(
                data: sliderTheme,
                child: Slider(
                  value: layer.x,
                  min: -1,
                  max: 1,
                  divisions: 200,
                  onChanged: onX,
                ),
              ),
            ),
            _sliderRow(
              label: 'Y',
              valueLabel: layer.y.toStringAsFixed(2),
              child: SliderTheme(
                data: sliderTheme,
                child: Slider(
                  value: layer.y,
                  min: -1,
                  max: 1,
                  divisions: 200,
                  onChanged: onY,
                ),
              ),
            ),
            _sliderRow(
              label: 'Size',
              valueLabel: '${layer.scale.toStringAsFixed(1)}x',
              child: SliderTheme(
                data: sliderTheme,
                child: Slider(
                  value: layer.scale,
                  min: 0.1,
                  max: 5,
                  divisions: 49,
                  onChanged: onScale,
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: _sliderRow(
                    label: 'Rot',
                    valueLabel: '${layer.rotation}°',
                    child: SliderTheme(
                      data: sliderTheme,
                      child: Slider(
                        value: layer.rotation.toDouble(),
                        min: -180,
                        max: 180,
                        divisions: 360,
                        onChanged: (v) => onRotation(v.round()),
                      ),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    onX(0);
                    onY(0);
                  },
                  child: Text(
                    'Center',
                    style: TextStyle(
                      color: home.linkTextColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _sliderRow({
    required String label,
    required String valueLabel,
    required Widget child,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 34,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.grey,
            ),
          ),
        ),
        SizedBox(
          width: 36,
          child: Text(
            valueLabel,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}
