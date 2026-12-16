// InShot-style effects browser: category pills + square thumbnail gallery.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../export/utils/visual_effect_export_mapper.dart';
import '../../projects/models/preview_look.dart';
import '../utils/editor_ui_scale.dart';
import 'editor_tool_panel_shell.dart';

class EditorEffectsPanel extends StatefulWidget {
  const EditorEffectsPanel({
    super.key,
    required this.onPreview,
    required this.onConfirm,
    required this.onCancel,
    this.committedId,
    this.committedIntensity = 1.0,
    this.onIntensityPreview,
  });

  final ValueChanged<String?> onPreview;
  final void Function(String id, double intensity) onConfirm;
  final VoidCallback onCancel;
  final String? committedId;
  final double committedIntensity;
  final ValueChanged<double>? onIntensityPreview;

  @override
  State<EditorEffectsPanel> createState() => _EditorEffectsPanelState();
}

class _EditorEffectsPanelState extends State<EditorEffectsPanel> {
  String _category = visualEffectCategories.first;
  String? _picked;
  late double _intensity;

  @override
  void initState() {
    super.initState();
    _picked = widget.committedId;
    _intensity = widget.committedIntensity.clamp(0.0, 1.0);
    // Open the category that contains the committed effect.
    final id = widget.committedId;
    if (id != null && id.isNotEmpty && id != 'none') {
      for (final e in visualEffectCatalog) {
        if (e.id == id) {
          _category = e.category;
          break;
        }
      }
    }
  }

  List<VisualEffectSpec> get _items {
    final inCat =
        visualEffectCatalog.where((e) => e.category == _category).toList();
    // Always show ORIGINAL first (from Basic catalog).
    final original = visualEffectCatalog.firstWhere(
      (e) => e.id == 'none',
      orElse: () => const VisualEffectSpec(
        id: 'none',
        category: 'Basic',
        label: 'ORIGINAL',
        color: Color(0xFF6B7280),
      ),
    );
    if (_category == 'Basic') return inCat;
    return [original, ...inCat.where((e) => e.id != 'none')];
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final items = _items;
    final pillH = editorScaled(context, 34);

    return EditorToolPanelShell(
      title: 'Effect',
      onBack: () {
        widget.onPreview(null);
        widget.onCancel();
      },
      onConfirm: () {
        widget.onConfirm(_picked ?? 'none', _intensity);
      },
      height: null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: pillH,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: visualEffectCategories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final name = visualEffectCategories[index];
                final selected = name == _category;
                return GestureDetector(
                  onTap: () => setState(() => _category = name),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      name,
                      style: TextStyle(
                        color: selected
                            ? const Color(0xFF111827)
                            : home.brandTextColor.withValues(alpha: 0.9),
                        fontSize: 13,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          if ((_picked ?? 'none') != 'none') ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Text(
                    'Intensity',
                    style: TextStyle(
                      color: home.brandTextColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${(_intensity * 100).round()}%',
                    style: TextStyle(
                      color: home.actionLabelColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Slider(
              value: _intensity,
              min: 0,
              max: 1,
              onChanged: (v) {
                setState(() => _intensity = v);
                widget.onIntensityPreview?.call(v);
              },
            ),
          ],
          // Square thumbs — side = available height (compact dock).
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final side = constraints.maxHeight <= 0
                    ? 0.0
                    : math.min(constraints.maxHeight, 104.0);
                return Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    height: side,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final selected = (_picked ?? 'none') == item.id;
                        final previewOnly = isPreviewOnlyVisualEffect(
                          item.id == 'none' ? null : item.id,
                        );
                        return GestureDetector(
                          onTap: () {
                            setState(() => _picked = item.id);
                            widget.onPreview(
                              item.id == 'none' ? null : item.id,
                            );
                          },
                          child: SizedBox(
                            width: side,
                            height: side,
                            child: _EffectThumb(
                              item: item,
                              selected: selected,
                              previewOnly: previewOnly,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _EffectThumb extends StatelessWidget {
  const _EffectThumb({
    required this.item,
    required this.selected,
    required this.previewOnly,
  });

  final VisualEffectSpec item;
  final bool selected;
  final bool previewOnly;

  @override
  Widget build(BuildContext context) {
    final isOriginal = item.id == 'none';
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: selected
              ? const Color(0xFF7DD3FC)
              : Colors.white.withValues(alpha: 0.12),
          width: selected ? 2.5 : 1,
        ),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: const Color(0xFF7DD3FC).withValues(alpha: 0.35),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  item.color,
                  Color.lerp(item.color, Colors.black, 0.35) ?? item.color,
                  Color.lerp(item.color, Colors.white, 0.15) ?? item.color,
                ],
              ),
            ),
          ),
          if (!isOriginal)
            Align(
              alignment: const Alignment(0, -0.12),
              child: Icon(
                _iconFor(item.id),
                size: 28,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            )
          else
            Center(
              child: Icon(
                Icons.block_rounded,
                size: 30,
                color: Colors.white.withValues(alpha: 0.75),
              ),
            ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              color: item.accent.withValues(alpha: 0.92),
              child: Text(
                item.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF0F172A),
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.2,
                  height: 1.1,
                ),
              ),
            ),
          ),
          if (previewOnly)
            Positioned(
              top: 4,
              right: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'PREVIEW',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 7,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  IconData _iconFor(String id) {
    return switch (id) {
      'slow_zoom' || 'zoom' || 'beat_zoom' => Icons.zoom_in_rounded,
      'jump_zoom' => Icons.zoom_in_map_rounded,
      'zoom_out' => Icons.zoom_out_rounded,
      'tremble' || 'shake' || 'vibrate' || 'thrill' => Icons.vibration_rounded,
      'glitch' || 'rgb' || 'scan' => Icons.tv_rounded,
      'fade_in' || 'fade_out' || 'fade_blink' => Icons.opacity_rounded,
      'blur' || 'glass' || 'soft_blur' || 'motion_blur' || 'radial_blur' =>
        Icons.blur_on_rounded,
      'grain' || 'noise' || 'sepia' || 'cinema' || 'vintage' || 'polaroid' =>
        Icons.movie_filter_rounded,
      'flash' || 'light' || 'flare' || 'sparkle' || 'confetti' =>
        Icons.wb_sunny_rounded,
      'bounce' => Icons.swipe_vertical_rounded,
      'mirror' => Icons.flip_rounded,
      'warp' || 'distortion' || 'net' => Icons.waves_rounded,
      'vhs' => Icons.videocam_rounded,
      'vivid' || 'pop' => Icons.palette_rounded,
      _ => Icons.auto_awesome_rounded,
    };
  }
}
