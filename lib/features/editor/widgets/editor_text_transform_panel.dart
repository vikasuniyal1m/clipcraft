// Text transform panel — Position, Scale, Rotation, Opacity controls.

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

    return EditorToolPanelShell(
      title: 'Transform',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 320,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionHeader('POSITION'),
              _buildPositionXRow(home, context),
              const SizedBox(height: 8),
              _buildPositionYRow(home, context),
              const SizedBox(height: 16),
              
              _buildSectionHeader('SCALE'),
              _buildScaleRow(home, context),
              const SizedBox(height: 16),
              
              _buildSectionHeader('ROTATION'),
              _buildRotationRow(home, context),
              const SizedBox(height: 16),
              
              _buildSectionHeader('OPACITY'),
              _buildOpacityRow(home, context),
              const SizedBox(height: 8),
              _buildSnapToCenterButton(home),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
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

  Widget _buildPositionXRow(EditorHomeTheme home, BuildContext context) {
    return Row(
      children: [
        Text(
          'X: ${layer.x.toStringAsFixed(2)}',
          style: TextStyle(
            color: home.brandTextColor,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: home.actionVideoColor,
              inactiveTrackColor: home.actionVideoColor.withValues(alpha: 0.22),
              thumbColor: home.actionVideoColor,
              trackHeight: 3,
            ),
            child: Slider(
              value: layer.x,
              min: -1.0,
              max: 1.0,
              divisions: 200,
              onChanged: onX,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPositionYRow(EditorHomeTheme home, BuildContext context) {
    return Row(
      children: [
        Text(
          'Y: ${layer.y.toStringAsFixed(2)}',
          style: TextStyle(
            color: home.brandTextColor,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: home.actionVideoColor,
              inactiveTrackColor: home.actionVideoColor.withValues(alpha: 0.22),
              thumbColor: home.actionVideoColor,
              trackHeight: 3,
            ),
            child: Slider(
              value: layer.y,
              min: -1.0,
              max: 1.0,
              divisions: 200,
              onChanged: onY,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildScaleRow(EditorHomeTheme home, BuildContext context) {
    return Row(
      children: [
        Text(
          '${layer.scale.toStringAsFixed(1)}x',
          style: TextStyle(
            color: home.brandTextColor,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: home.actionVideoColor,
              inactiveTrackColor: home.actionVideoColor.withValues(alpha: 0.22),
              thumbColor: home.actionVideoColor,
              trackHeight: 3,
            ),
            child: Slider(
              value: layer.scale,
              min: 0.1,
              max: 5.0,
              divisions: 49,
              onChanged: onScale,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildRotationRow(EditorHomeTheme home, BuildContext context) {
    return Row(
      children: [
        Text(
          '${layer.rotation}°',
          style: TextStyle(
            color: home.brandTextColor,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: home.actionVideoColor,
              inactiveTrackColor: home.actionVideoColor.withValues(alpha: 0.22),
              thumbColor: home.actionVideoColor,
              trackHeight: 3,
            ),
            child: Slider(
              value: layer.rotation.toDouble(),
              min: -180,
              max: 180,
              divisions: 360,
              onChanged: (value) => onRotation(value.round()),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOpacityRow(EditorHomeTheme home, BuildContext context) {
    return Row(
      children: [
        Text(
          '${(layer.opacity * 100).round()}%',
          style: TextStyle(
            color: home.brandTextColor,
            fontWeight: FontWeight.w600,
            fontSize: 14,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: home.actionVideoColor,
              inactiveTrackColor: home.actionVideoColor.withValues(alpha: 0.22),
              thumbColor: home.actionVideoColor,
              trackHeight: 3,
            ),
            child: Slider(
              value: layer.opacity,
              min: 0.0,
              max: 1.0,
              divisions: 100,
              onChanged: onOpacity,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSnapToCenterButton(EditorHomeTheme home) {
    return GestureDetector(
      onTap: () {
        onX(0.0);
        onY(0.0);
      },
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: home.actionVideoColor.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: home.actionVideoColor, width: 1),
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
    );
  }
}