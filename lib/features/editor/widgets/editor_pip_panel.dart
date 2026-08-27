// PIP tool panel — add video/image, transform, mask, reorder, delete.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/pip_layer.dart';
import 'editor_tool_panel_shell.dart';

/// Compact controls for adding and adjusting PIP overlays.
class EditorPipPanel extends StatefulWidget {
  const EditorPipPanel({
    super.key,
    required this.onConfirm,
    required this.onAddPipVideo,
    required this.onAddPipImage,
    this.selectedLayer,
    this.onChanged,
    this.onDelete,
    this.onBringToFront,
    this.onBringForward,
    this.onSendBackward,
    this.onSendToBack,
    this.isAdding = false,
  });

  final VoidCallback onConfirm;
  final VoidCallback onAddPipVideo;
  final VoidCallback onAddPipImage;
  final PipLayer? selectedLayer;
  final ValueChanged<PipLayer>? onChanged;
  final VoidCallback? onDelete;
  final VoidCallback? onBringToFront;
  final VoidCallback? onBringForward;
  final VoidCallback? onSendBackward;
  final VoidCallback? onSendToBack;
  final bool isAdding;

  @override
  State<EditorPipPanel> createState() => _EditorPipPanelState();
}

class _EditorPipPanelState extends State<EditorPipPanel> {
  PipLayer? _draft;

  PipLayer? get _layer => _draft ?? widget.selectedLayer;

  @override
  void didUpdateWidget(covariant EditorPipPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedLayer?.id != oldWidget.selectedLayer?.id) {
      _draft = null;
    } else if (widget.selectedLayer != null &&
        _draft != null &&
        widget.selectedLayer!.id == _draft!.id &&
        widget.selectedLayer != oldWidget.selectedLayer) {
      // Keep draft while user is dragging sliders; reset when external change
      // is unrelated (e.g. selection from timeline).
    }
  }

  void _emit(PipLayer next) {
    setState(() => _draft = next);
    widget.onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final layer = _layer;

    return EditorToolPanelShell(
      title: 'PIP',
      onConfirm: widget.onConfirm,
      height: layer == null ? 168 : 420,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: widget.isAdding ? null : widget.onAddPipVideo,
                      icon: const Icon(Icons.videocam_rounded, size: 18),
                      label: Text(
                        widget.isAdding ? 'Adding…' : 'Video',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: widget.isAdding ? null : widget.onAddPipImage,
                      icon: const Icon(Icons.image_rounded, size: 18),
                      label: const Text('Image', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Drag on preview to move. Select a PIP to adjust.',
                style: TextStyle(
                  color: home.sectionLabelColor,
                  fontSize: 11,
                  height: 1.3,
                ),
              ),
              if (layer != null) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: widget.onDelete,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFEF4444),
                      side: const BorderSide(color: Color(0xFFEF4444)),
                    ),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Delete PIP'),
                  ),
                ),
                const SizedBox(height: 10),
                _sliderRow(
                  home,
                  label: 'Size',
                  valueLabel: '${(layer.scale * 100).round()}%',
                  value: layer.scale.clamp(0.4, 2.5),
                  min: 0.4,
                  max: 2.5,
                  onChanged: (v) => _emit(layer.copyWith(scale: v)),
                ),
                _sliderRow(
                  home,
                  label: 'Opacity',
                  valueLabel: '${(layer.opacity * 100).round()}%',
                  value: layer.opacity.clamp(0.0, 1.0),
                  min: 0,
                  max: 1,
                  onChanged: (v) => _emit(layer.copyWith(opacity: v)),
                ),
                _sliderRow(
                  home,
                  label: 'Rotate',
                  valueLabel: '${layer.rotation}°',
                  value: layer.rotation.toDouble().clamp(-180, 180),
                  min: -180,
                  max: 180,
                  divisions: 72,
                  onChanged: (v) =>
                      _emit(layer.copyWith(rotation: v.round())),
                ),
                _sliderRow(
                  home,
                  label: 'Crop',
                  valueLabel: '${(layer.cropInset * 100).round()}%',
                  value: layer.cropInset.clamp(0.0, 0.4),
                  min: 0,
                  max: 0.4,
                  onChanged: (v) => _emit(layer.copyWith(cropInset: v)),
                ),
                const SizedBox(height: 4),
                Text(
                  'Mask',
                  style: TextStyle(
                    color: home.brandTextColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final mask in PipMask.values)
                      ChoiceChip(
                        label: Text(
                          switch (mask) {
                            PipMask.none => 'None',
                            PipMask.rounded => 'Rounded',
                            PipMask.circle => 'Circle',
                          },
                          style: const TextStyle(fontSize: 11),
                        ),
                        selected: layer.mask == mask,
                        onSelected: (_) => _emit(layer.copyWith(mask: mask)),
                        visualDensity: VisualDensity.compact,
                        selectedColor:
                            home.linkTextColor.withValues(alpha: 0.22),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Layer order',
                  style: TextStyle(
                    color: home.brandTextColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    _orderBtn(
                      home,
                      icon: Icons.flip_to_front_rounded,
                      label: 'Front',
                      onTap: widget.onBringToFront,
                    ),
                    _orderBtn(
                      home,
                      icon: Icons.keyboard_arrow_up_rounded,
                      label: 'Up',
                      onTap: widget.onBringForward,
                    ),
                    _orderBtn(
                      home,
                      icon: Icons.keyboard_arrow_down_rounded,
                      label: 'Down',
                      onTap: widget.onSendBackward,
                    ),
                    _orderBtn(
                      home,
                      icon: Icons.flip_to_back_rounded,
                      label: 'Back',
                      onTap: widget.onSendToBack,
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _sliderRow(
    EditorHomeTheme home, {
    required String label,
    required String valueLabel,
    required double value,
    required double min,
    required double max,
    int? divisions,
    required ValueChanged<double> onChanged,
  }) {
    return Column(
      children: [
        Row(
          children: [
            Text(
              label,
              style: TextStyle(
                color: home.brandTextColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
            Text(
              valueLabel,
              style: TextStyle(
                color: home.sectionLabelColor,
                fontSize: 11,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: home.linkTextColor,
            inactiveTrackColor: home.linkTextColor.withValues(alpha: 0.22),
            thumbColor: home.linkTextColor,
            trackHeight: 3,
          ),
          child: Slider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  Widget _orderBtn(
    EditorHomeTheme home, {
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            children: [
              Icon(icon, size: 18, color: home.linkTextColor),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: home.brandTextColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
