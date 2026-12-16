// PIP tool panel — add video/image, transform, mask, reorder, delete.

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/chroma_key_state.dart';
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
  bool _sliding = false;
  Timer? _persistThrottle;
  final _scroll = ScrollController();
  bool _moreBelow = false;

  PipLayer? get _layer => _draft ?? widget.selectedLayer;

  @override
  void initState() {
    super.initState();
    _draft = widget.selectedLayer;
    _scroll.addListener(_updateMoreHint);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateMoreHint());
  }

  @override
  void dispose() {
    _persistThrottle?.cancel();
    _scroll.removeListener(_updateMoreHint);
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant EditorPipPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.selectedLayer;
    final prev = oldWidget.selectedLayer;
    if (next?.id != prev?.id) {
      _draft = next;
      _sliding = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _updateMoreHint());
      return;
    }
    // Don't clobber in-progress slider with async project rebuilds.
    if (!_sliding && next != null && _draft?.id == next.id) {
      _draft = next;
    }
  }

  void _updateMoreHint() {
    if (!_scroll.hasClients) {
      if (_moreBelow) setState(() => _moreBelow = false);
      return;
    }
    final pos = _scroll.position;
    final more = pos.maxScrollExtent > 8 &&
        pos.pixels < pos.maxScrollExtent - 8;
    if (more != _moreBelow) setState(() => _moreBelow = more);
  }

  void _patch(PipLayer Function(PipLayer base) edit, {bool commit = false}) {
    final base = _layer;
    if (base == null) return;
    final next = edit(base);
    setState(() => _draft = next);
    if (commit) {
      _persistThrottle?.cancel();
      widget.onChanged?.call(next);
      return;
    }
    // Throttle project writes so the slider stays smooth.
    _persistThrottle?.cancel();
    _persistThrottle = Timer(const Duration(milliseconds: 60), () {
      widget.onChanged?.call(next);
    });
  }

  void _sliderStart() => _sliding = true;

  void _sliderEnd() {
    _sliding = false;
    final d = _draft;
    if (d != null) {
      _persistThrottle?.cancel();
      widget.onChanged?.call(d);
    }
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final layer = _layer;

    return EditorToolPanelShell(
      title: 'PIP',
      onConfirm: widget.onConfirm,
      height: layer == null ? 120 : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 2, 10, 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Compact action strip — leaves room for sliders.
            SizedBox(
              height: 36,
              child: Row(
                children: [
                  Expanded(
                    child: _MiniAction(
                      icon: Icons.videocam_rounded,
                      label: widget.isAdding ? '…' : 'Video',
                      filled: true,
                      onTap: widget.isAdding ? null : widget.onAddPipVideo,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _MiniAction(
                      icon: Icons.image_rounded,
                      label: 'Image',
                      filled: false,
                      onTap: widget.isAdding ? null : widget.onAddPipImage,
                    ),
                  ),
                  if (layer != null) ...[
                    const SizedBox(width: 6),
                    SizedBox(
                      width: 40,
                      child: _MiniAction(
                        icon: Icons.delete_outline_rounded,
                        label: null,
                        filled: false,
                        danger: true,
                        onTap: widget.onDelete,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              layer == null
                  ? 'Add a PIP, then drag it on the preview.'
                  : 'Drag to move · scroll for more',
              style: TextStyle(
                color: home.sectionLabelColor,
                fontSize: 10,
                height: 1.2,
              ),
            ),
            if (layer != null) ...[
              const SizedBox(height: 2),
              Expanded(
                child: Stack(
                  clipBehavior: Clip.hardEdge,
                  children: [
                    NotificationListener<ScrollNotification>(
                      onNotification: (_) {
                        _updateMoreHint();
                        return false;
                      },
                      child: SingleChildScrollView(
                        controller: _scroll,
                        physics: const BouncingScrollPhysics(
                          parent: AlwaysScrollableScrollPhysics(),
                        ),
                        padding: const EdgeInsets.only(bottom: 28, top: 2),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _sliderRow(
                              home,
                              label: 'Size',
                              valueLabel: '${(layer.scale * 100).round()}%',
                              value: layer.scale.clamp(0.4, 2.5),
                              min: 0.4,
                              max: 2.5,
                              onChanged: (v) => _patch(
                                (b) => b.copyWith(scale: v),
                              ),
                            ),
                            _sliderRow(
                              home,
                              label: 'Opacity',
                              valueLabel: '${(layer.opacity * 100).round()}%',
                              value: layer.opacity.clamp(0.0, 1.0),
                              min: 0,
                              max: 1,
                              onChanged: (v) => _patch(
                                (b) => b.copyWith(opacity: v),
                              ),
                            ),
                            _sliderRow(
                              home,
                              label: 'Rotate',
                              valueLabel: '${layer.rotation}°',
                              value: layer.rotation.toDouble().clamp(-180, 180),
                              min: -180,
                              max: 180,
                              divisions: 72,
                              onChanged: (v) => _patch(
                                (b) => b.copyWith(rotation: v.round()),
                              ),
                            ),
                            _sliderRow(
                              home,
                              label: 'Crop',
                              valueLabel:
                                  '${(layer.cropInset * 100).round()}%',
                              value: layer.cropInset.clamp(0.0, 0.4),
                              min: 0,
                              max: 0.4,
                              onChanged: (v) => _patch(
                                (b) => b.copyWith(cropInset: v),
                              ),
                            ),
                            const SizedBox(height: 2),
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
                              runSpacing: 4,
                              children: [
                                for (final mask in PipMask.values)
                                  ChoiceChip(
                                    label: Text(
                                      switch (mask) {
                                        PipMask.none => 'None',
                                        PipMask.rounded => 'Rounded',
                                        PipMask.circle => 'Circle',
                                        PipMask.soft => 'Soft',
                                        PipMask.brush => 'Brush',
                                      },
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    selected: layer.mask == mask,
                                    onSelected: (_) => _patch(
                                      (b) => b.copyWith(
                                        mask: mask,
                                        maskSoftness: mask == PipMask.soft
                                            ? (b.maskSoftness < 0.15
                                                ? 0.45
                                                : b.maskSoftness)
                                            : b.maskSoftness,
                                      ),
                                      commit: true,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    selectedColor: home.linkTextColor
                                        .withValues(alpha: 0.22),
                                  ),
                              ],
                            ),
                            if (layer.mask != PipMask.none) ...[
                              const SizedBox(height: 6),
                              Text(
                                'Edge soft ${(layer.maskSoftness * 100).round()}%',
                                style: TextStyle(
                                  color: home.brandTextColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Slider(
                                value: layer.maskSoftness.clamp(0.0, 1.0),
                                min: 0,
                                max: 1,
                                onChanged: (v) => _patch(
                                  (b) => b.copyWith(maskSoftness: v),
                                ),
                                onChangeEnd: (v) => _patch(
                                  (b) => b.copyWith(maskSoftness: v),
                                  commit: true,
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Text(
                                  'Remove background',
                                  style: TextStyle(
                                    color: home.brandTextColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const Spacer(),
                                Switch(
                                  value: layer.chromaKey.enabled,
                                  onChanged: (on) => _patch(
                                    (b) => b.copyWith(
                                      chromaKey:
                                          b.chromaKey.copyWith(enabled: on),
                                    ),
                                    commit: true,
                                  ),
                                ),
                              ],
                            ),
                            if (layer.chromaKey.enabled) ...[
                              Wrap(
                                spacing: 8,
                                children: [
                                  for (final preset in kChromaKeyPresets)
                                    GestureDetector(
                                      onTap: () => _patch(
                                        (b) => b.copyWith(
                                          chromaKey: b.chromaKey
                                              .copyWith(keyColor: preset.color),
                                        ),
                                        commit: true,
                                      ),
                                      child: Container(
                                        width: 24,
                                        height: 24,
                                        decoration: BoxDecoration(
                                          color: Color(preset.color),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: preset.color ==
                                                    layer.chromaKey.keyColor
                                                ? home.linkTextColor
                                                : home.cardShadowColor
                                                    .withValues(alpha: 0.5),
                                            width: preset.color ==
                                                    layer.chromaKey.keyColor
                                                ? 2.5
                                                : 1,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              _sliderRow(
                                home,
                                label: 'Strength',
                                valueLabel:
                                    '${(layer.chromaKey.similarity * 100).round()}%',
                                value: layer.chromaKey.similarity
                                    .clamp(0.01, 1.0),
                                min: 0.01,
                                max: 1,
                                onChanged: (v) => _patch(
                                  (b) => b.copyWith(
                                    chromaKey:
                                        b.chromaKey.copyWith(similarity: v),
                                  ),
                                ),
                              ),
                              _sliderRow(
                                home,
                                label: 'Edge',
                                valueLabel:
                                    '${(layer.chromaKey.blend * 100).round()}%',
                                value: layer.chromaKey.blend.clamp(0.0, 1.0),
                                min: 0,
                                max: 1,
                                onChanged: (v) => _patch(
                                  (b) => b.copyWith(
                                    chromaKey: b.chromaKey.copyWith(blend: v),
                                  ),
                                ),
                              ),
                              Text(
                                'Applied when you export.',
                                style: TextStyle(
                                  color: home.sectionLabelColor,
                                  fontSize: 10,
                                ),
                              ),
                            ],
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
                        ),
                      ),
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: IgnorePointer(
                        child: AnimatedOpacity(
                          opacity: _moreBelow ? 1 : 0,
                          duration: const Duration(milliseconds: 180),
                          child: Container(
                            padding: const EdgeInsets.only(top: 16, bottom: 2),
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  home.createCardColor.withValues(alpha: 0),
                                  home.createCardColor.withValues(alpha: 0.92),
                                  home.createCardColor,
                                ],
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 20,
                                  color: home.linkTextColor,
                                ),
                                Text(
                                  'More options',
                                  style: TextStyle(
                                    color: home.linkTextColor,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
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
    final safe = value.clamp(min, max).toDouble();
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
              overlayColor: home.linkTextColor.withValues(alpha: 0.12),
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            ),
            child: SizedBox(
              height: 32,
              child: Slider(
                value: safe,
                min: min,
                max: max,
                divisions: divisions,
                onChangeStart: (_) => _sliderStart(),
                onChanged: onChanged,
                onChangeEnd: (_) => _sliderEnd(),
              ),
            ),
          ),
        ],
      ),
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
            mainAxisSize: MainAxisSize.min,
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

class _MiniAction extends StatelessWidget {
  const _MiniAction({
    required this.icon,
    required this.label,
    required this.filled,
    required this.onTap,
    this.danger = false,
  });

  final IconData icon;
  final String? label;
  final bool filled;
  final bool danger;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final fg = danger
        ? const Color(0xFFEF4444)
        : filled
            ? Colors.white
            : home.brandTextColor;
    final bg = danger
        ? const Color(0xFFEF4444).withValues(alpha: 0.12)
        : filled
            ? home.linkTextColor
            : home.linkTextColor.withValues(alpha: 0.12);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: 36,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: fg),
              if (label != null) ...[
                const SizedBox(width: 4),
                Text(
                  label!,
                  style: TextStyle(
                    color: fg,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
