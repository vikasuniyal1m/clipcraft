// Canvas inline panel — InShot Canvas page (align, zoom, aspects).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/canvas_preset.dart';
import '../../projects/models/editor_project.dart';
import 'editor_tool_panel_shell.dart';

/// Inline Canvas chrome under the preview.
class EditorCanvasPanel extends StatelessWidget {
  const EditorCanvasPanel({
    super.key,
    required this.draft,
    required this.onChanged,
    required this.onConfirm,
  });

  final ProjectCanvas draft;
  final ValueChanged<ProjectCanvas> onChanged;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return EditorToolPanelShell(
      title: 'Canvas',
      onConfirm: onConfirm,
      height: 196,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 8, 0),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Align left',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onChanged(
                    draft.copyWith(contentOffsetX: -1),
                  ),
                  icon: Icon(
                    Icons.align_horizontal_left_rounded,
                    color: home.brandTextColor,
                    size: 22,
                  ),
                ),
                IconButton(
                  tooltip: 'Align right',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onChanged(
                    draft.copyWith(contentOffsetX: 1),
                  ),
                  icon: Icon(
                    Icons.align_horizontal_right_rounded,
                    color: home.brandTextColor,
                    size: 22,
                  ),
                ),
                Expanded(
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: home.brandTextColor,
                      inactiveTrackColor:
                          home.brandTextColor.withValues(alpha: 0.28),
                      thumbColor: home.brandTextColor,
                      overlayColor: home.brandTextColor.withValues(alpha: 0.12),
                      trackHeight: 2.5,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 8,
                      ),
                    ),
                    child: Slider(
                      value: draft.contentScale.toDouble(),
                      min: -50,
                      max: 50,
                      divisions: 100,
                      onChanged: (v) {
                        onChanged(draft.copyWith(contentScale: v.round()));
                      },
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Center',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onChanged(
                    draft.copyWith(
                      contentOffsetX: 0,
                      contentOffsetY: 0,
                    ),
                  ),
                  icon: Icon(
                    Icons.open_with_rounded,
                    color: home.brandTextColor,
                    size: 22,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              itemCount: CanvasPresetX.editorAspects.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final aspect = CanvasPresetX.editorAspects[index];
                final selected = draft.preset == aspect;
                return _AspectTile(
                  aspect: aspect,
                  selected: selected,
                  onTap: () {
                    if (aspect == CanvasPreset.fit) {
                      onChanged(
                        draft.copyWith(
                          preset: aspect,
                          contentScale: 0,
                          contentOffsetX: 0,
                          contentOffsetY: 0,
                        ),
                      );
                    } else {
                      onChanged(draft.copyWith(preset: aspect));
                    }
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AspectTile extends StatelessWidget {
  const _AspectTile({
    required this.aspect,
    required this.selected,
    required this.onTap,
  });

  final CanvasPreset aspect;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final bg = selected ? home.brandTextColor : home.createCardColor;
    final fg = selected ? home.createCardColor : home.brandTextColor;
    final size = _tileSize(aspect);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: size.width,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Expanded(
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: size.boxWidth,
                      height: size.boxHeight,
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(aspect.tileIcon, color: fg, size: 18),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                aspect.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: home.brandTextColor,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  ({double width, double boxWidth, double boxHeight}) _tileSize(
    CanvasPreset aspect,
  ) {
    switch (aspect) {
      case CanvasPreset.fit:
        return (width: 56, boxWidth: 42, boxHeight: 42);
      case CanvasPreset.square11:
        return (width: 52, boxWidth: 36, boxHeight: 36);
      case CanvasPreset.ratio45:
        return (width: 48, boxWidth: 30, boxHeight: 38);
      case CanvasPreset.portrait916:
        return (width: 46, boxWidth: 24, boxHeight: 42);
      case CanvasPreset.landscape169:
        return (width: 64, boxWidth: 48, boxHeight: 28);
      case CanvasPreset.ratio34:
        return (width: 48, boxWidth: 28, boxHeight: 38);
      case CanvasPreset.ratio43:
        return (width: 58, boxWidth: 42, boxHeight: 32);
      case CanvasPreset.ratio23:
        return (width: 46, boxWidth: 26, boxHeight: 40);
      case CanvasPreset.ratio32:
        return (width: 58, boxWidth: 42, boxHeight: 28);
      case CanvasPreset.ratio2351:
        return (width: 68, boxWidth: 52, boxHeight: 22);
      case CanvasPreset.ratio21:
        return (width: 62, boxWidth: 46, boxHeight: 24);
      case CanvasPreset.ratio12:
        return (width: 44, boxWidth: 22, boxHeight: 44);
    }
  }
}
