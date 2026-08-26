// InShot-style effects browser with temporary live preview.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/preview_look.dart';
import 'editor_tool_panel_shell.dart';

class EditorEffectsPanel extends StatefulWidget {
  const EditorEffectsPanel({
    super.key,
    required this.onPreview,
    required this.onConfirm,
    required this.onCancel,
    this.committedId,
  });

  final ValueChanged<String?> onPreview;
  final ValueChanged<String> onConfirm;
  final VoidCallback onCancel;
  final String? committedId;

  @override
  State<EditorEffectsPanel> createState() => _EditorEffectsPanelState();
}

class _EditorEffectsPanelState extends State<EditorEffectsPanel> {
  String _category = visualEffectCategories.first;
  String? _picked;

  @override
  void initState() {
    super.initState();
    _picked = widget.committedId;
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final items =
        visualEffectCatalog.where((e) => e.category == _category).toList();

    return EditorToolPanelShell(
      title: 'Effect',
      onBack: () {
        widget.onPreview(null);
        widget.onCancel();
      },
      onConfirm: () {
        widget.onConfirm(_picked ?? 'none');
      },
      height: 180,
      child: Column(
        children: [
          SizedBox(
            height: 32,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: visualEffectCategories.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final name = visualEffectCategories[index];
                final selected = name == _category;
                return ChoiceChip(
                  label: Text(name, style: const TextStyle(fontSize: 11)),
                  selected: selected,
                  onSelected: (_) => setState(() => _category = name),
                  visualDensity: VisualDensity.compact,
                  selectedColor: home.linkTextColor.withValues(alpha: 0.2),
                );
              },
            ),
          ),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final item = items[index];
                final selected = _picked == item.id;
                return GestureDetector(
                  onTap: () {
                    setState(() => _picked = item.id);
                    widget.onPreview(item.id == 'none' ? null : item.id);
                  },
                  child: SizedBox(
                    width: 64,
                    child: Column(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: item.color,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? home.linkTextColor
                                  : Colors.white24,
                              width: selected ? 2 : 1,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: home.brandTextColor,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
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
