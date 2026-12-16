// Clip-to-clip transition picker (dissolve / fade / slide).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/clip_transition.dart';
import 'editor_tool_panel_shell.dart';

/// Inline Transition chrome under the preview.
class EditorTransitionPanel extends StatefulWidget {
  const EditorTransitionPanel({
    super.key,
    required this.initialType,
    required this.initialDurationMs,
    required this.maxDurationMs,
    required this.pairLabel,
    required this.onChanged,
    required this.onConfirm,
    required this.onCancel,
  });

  final String? initialType;
  final int initialDurationMs;
  final int maxDurationMs;
  final String pairLabel;
  final void Function(String? type, int durationMs) onChanged;
  final void Function(String? type, int durationMs) onConfirm;
  final VoidCallback onCancel;

  @override
  State<EditorTransitionPanel> createState() => _EditorTransitionPanelState();
}

class _EditorTransitionPanelState extends State<EditorTransitionPanel> {
  late String _picked;
  late double _durationMs;

  @override
  void initState() {
    super.initState();
    _picked = widget.initialType ?? ClipTransitionType.none;
    if (!clipTransitionCatalog.any((e) => e.id == _picked)) {
      _picked = ClipTransitionType.none;
    }
    _durationMs = widget.initialDurationMs.toDouble().clamp(
          80,
          widget.maxDurationMs.toDouble().clamp(80, 2000),
        );
  }

  IconData _iconFor(String id) {
    return switch (id) {
      ClipTransitionType.none => Icons.close_rounded,
      ClipTransitionType.dissolve => Icons.gradient_rounded,
      ClipTransitionType.fadeToBlack => Icons.brightness_2_rounded,
      ClipTransitionType.fadeToWhite => Icons.wb_sunny_rounded,
      ClipTransitionType.slide => Icons.arrow_forward_rounded,
      ClipTransitionType.push => Icons.swap_horiz_rounded,
      ClipTransitionType.wipe => Icons.vertical_split_rounded,
      _ => Icons.movie_filter_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final maxMs = widget.maxDurationMs.clamp(80, 2000).toDouble();
    final durationEnabled = _picked != ClipTransitionType.none;

    return EditorToolPanelShell(
      title: 'Transition',
      onBack: widget.onCancel,
      onConfirm: () {
        widget.onConfirm(
          _picked == ClipTransitionType.none ? null : _picked,
          _durationMs.round(),
        );
      },
      height: 200,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 2),
              child: Text(
                widget.pairLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: home.actionLabelColor),
              ),
            ),
            SizedBox(
              height: 84,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
              itemCount: clipTransitionCatalog.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final item = clipTransitionCatalog[index];
                final selected = _picked == item.id;
                return GestureDetector(
                  onTap: () {
                    setState(() => _picked = item.id);
                    widget.onChanged(
                      item.id == ClipTransitionType.none ? null : item.id,
                      _durationMs.round(),
                    );
                  },
                  child: SizedBox(
                    width: 64,
                    child: Column(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: selected
                                ? home.linkTextColor.withValues(alpha: 0.2)
                                : home.createCardColor,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? home.linkTextColor
                                  : home.actionLabelColor
                                      .withValues(alpha: 0.25),
                            ),
                          ),
                          child: Icon(
                            _iconFor(item.id),
                            color: selected
                                ? home.linkTextColor
                                : home.actionLabelColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? home.linkTextColor
                                : home.actionLabelColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
            child: Row(
              children: [
                Text(
                  'Duration',
                  style: TextStyle(
                    fontSize: 11,
                    color: home.actionLabelColor,
                  ),
                ),
                Expanded(
                  child: Slider(
                    value: _durationMs.clamp(80, maxMs),
                    min: 80,
                    max: maxMs,
                    divisions: ((maxMs - 80) / 20).round().clamp(1, 100),
                    onChanged: durationEnabled
                        ? (v) => setState(() => _durationMs = v)
                        : null,
                    onChangeEnd: durationEnabled
                        ? (v) => widget.onChanged(
                              _picked == ClipTransitionType.none
                                  ? null
                                  : _picked,
                              v.round(),
                            )
                        : null,
                  ),
                ),
                Text(
                  '${(_durationMs / 1000).toStringAsFixed(1)}s',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: home.brandTextColor,
                  ),
                ),
              ],
            ),
          ),
        ],
        ),
      ),
    );
  }
}
