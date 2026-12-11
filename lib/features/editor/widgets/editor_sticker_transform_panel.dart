// Sticker transform panel — Position, Scale, Rotation, Opacity, Snap.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/sticker_layer.dart';
import 'editor_tool_panel_shell.dart';

/// Transform controls for a selected [StickerLayer].
class EditorStickerTransformPanel extends StatelessWidget {
  const EditorStickerTransformPanel({
    super.key,
    required this.layer,
    required this.onConfirm,
    required this.onBack,
    required this.onX,
    required this.onY,
    required this.onScale,
    required this.onRotation,
    required this.onOpacity,
    this.onBlendMode,
  });

  final StickerLayer layer;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<double> onX;
  final ValueChanged<double> onY;
  final ValueChanged<double> onScale;
  final ValueChanged<int> onRotation;
  final ValueChanged<double> onOpacity;
  final ValueChanged<StickerBlendMode>? onBlendMode;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return EditorToolPanelShell(
      title: 'Sticker Transform',
      onBack: onBack,
      onConfirm: onConfirm,
      height: null,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _header('POSITION'),
              _sliderRow(
                home: home,
                context: context,
                label: 'X: ${layer.x.toStringAsFixed(2)}',
                value: layer.x,
                min: -1,
                max: 1,
                divisions: 200,
                onChanged: onX,
              ),
              const SizedBox(height: 8),
              _sliderRow(
                home: home,
                context: context,
                label: 'Y: ${layer.y.toStringAsFixed(2)}',
                value: layer.y,
                min: -1,
                max: 1,
                divisions: 200,
                onChanged: onY,
              ),
              const SizedBox(height: 16),
              _header('SCALE'),
              _sliderRow(
                home: home,
                context: context,
                label: '${layer.scale.toStringAsFixed(1)}x',
                value: layer.scale,
                min: 0.1,
                max: 5,
                divisions: 49,
                onChanged: onScale,
              ),
              const SizedBox(height: 16),
              _header('ROTATION'),
              _sliderRow(
                home: home,
                context: context,
                label: '${layer.rotation}°',
                value: layer.rotation.toDouble(),
                min: -180,
                max: 180,
                divisions: 360,
                onChanged: (v) => onRotation(v.round()),
              ),
              const SizedBox(height: 16),
              _header('OPACITY'),
              _sliderRow(
                home: home,
                context: context,
                label: '${(layer.opacity * 100).round()}%',
                value: layer.opacity.clamp(0.0, 1.0),
                min: 0,
                max: 1,
                divisions: 100,
                onChanged: onOpacity,
              ),
              if (onBlendMode != null) ...[
                const SizedBox(height: 12),
                _header('BLEND'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final mode in StickerBlendMode.values)
                      ChoiceChip(
                        label: Text(stickerBlendModeLabel(mode)),
                        selected: layer.blendMode == mode,
                        onSelected: (_) => onBlendMode!(mode),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              GestureDetector(
                onTap: () {
                  onX(0);
                  onY(0);
                },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: home.actionVideoColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: home.actionVideoColor),
                  ),
                  child: Center(
                    child: Text(
                      'Snap to Center',
                      style: TextStyle(
                        color: home.actionVideoColor,
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: Colors.grey,
        ),
      ),
    );
  }

  Widget _sliderRow({
    required EditorHomeTheme home,
    required BuildContext context,
    required String label,
    required double value,
    required double min,
    required double max,
    required int divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: TextStyle(
              color: home.brandTextColor,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: home.actionVideoColor,
              inactiveTrackColor: home.actionVideoColor.withValues(alpha: 0.22),
              thumbColor: home.actionVideoColor,
              trackHeight: 3,
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}
