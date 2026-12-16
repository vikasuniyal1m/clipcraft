// Video canvas Background — Blur · Color · Gradient (InShot-style).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/editor_project.dart';
import 'editor_tool_panel_shell.dart';

/// Letterbox fill behind the video on the canvas.
class EditorBackgroundPanel extends StatelessWidget {
  const EditorBackgroundPanel({
    super.key,
    required this.canvas,
    required this.onChanged,
    required this.onConfirm,
    required this.onBack,
  });

  final ProjectCanvas canvas;
  final ValueChanged<ProjectCanvas> onChanged;
  final VoidCallback onConfirm;
  final VoidCallback onBack;

  static const _colors = <String>[
    '#000000',
    '#FFFFFF',
    '#1A1A2E',
    '#16213E',
    '#0F3460',
    '#E94560',
    '#F5A623',
    '#7ED321',
    '#4A90E2',
    '#9013FE',
  ];

  static const _gradients = <(String, String, String)>[
    ('Sunset', '#FF512F', '#DD2476'),
    ('Ocean', '#2193B0', '#6DD5ED'),
    ('Forest', '#134E5E', '#71B280'),
    ('Night', '#0F2027', '#2C5364'),
    ('Candy', '#F953C6', '#B91D73'),
    ('Gold', '#F2994A', '#F2C94C'),
  ];

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final fill = canvas.backgroundFill;

    return EditorToolPanelShell(
      title: 'Background',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 200,
      child: DefaultTabController(
        length: 3,
        initialIndex: fill == 'blur'
            ? 0
            : fill == 'gradient'
                ? 2
                : 1,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TabBar(
                labelColor: home.brandTextColor,
                unselectedLabelColor:
                    home.brandTextColor.withValues(alpha: 0.5),
                indicatorColor: home.linkTextColor,
                labelStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
                tabs: const [
                  Tab(text: 'Blur', height: 32),
                  Tab(text: 'Color', height: 32),
                  Tab(text: 'Gradient', height: 32),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: TabBarView(
                  children: [
                    _BlurTab(
                      selected: fill == 'blur',
                      onSelect: () => onChanged(
                        canvas.copyWith(
                          backgroundFill: 'blur',
                          backgroundColor: '#000000',
                        ),
                      ),
                      home: home,
                    ),
                    _ColorTab(
                      selectedHex: canvas.backgroundColor,
                      onSelect: (hex) => onChanged(
                        canvas.copyWith(
                          backgroundFill: 'color',
                          backgroundColor: hex,
                        ),
                      ),
                    ),
                    _GradientTab(
                      selectedA: canvas.backgroundColor,
                      selectedB: canvas.backgroundColorB,
                      onSelect: (a, b) => onChanged(
                        canvas.copyWith(
                          backgroundFill: 'gradient',
                          backgroundColor: a,
                          backgroundColorB: b,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BlurTab extends StatelessWidget {
  const _BlurTab({
    required this.selected,
    required this.onSelect,
    required this.home,
  });

  final bool selected;
  final VoidCallback onSelect;
  final EditorHomeTheme home;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ChoiceChip(
        label: const Text('Blur video edges'),
        selected: selected,
        onSelected: (_) => onSelect(),
        selectedColor: home.linkTextColor,
        labelStyle: TextStyle(
          color: selected ? Colors.white : home.brandTextColor,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ColorTab extends StatelessWidget {
  const _ColorTab({
    required this.selectedHex,
    required this.onSelect,
  });

  final String selectedHex;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      itemCount: EditorBackgroundPanel._colors.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 5,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
      ),
      itemBuilder: (context, index) {
        final hex = EditorBackgroundPanel._colors[index];
        final selected = hex.toUpperCase() == selectedHex.toUpperCase();
        return GestureDetector(
          onTap: () => onSelect(hex),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: _parseHex(hex),
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? Colors.white : Colors.white24,
                width: selected ? 2.5 : 1,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _GradientTab extends StatelessWidget {
  const _GradientTab({
    required this.selectedA,
    required this.selectedB,
    required this.onSelect,
  });

  final String selectedA;
  final String selectedB;
  final void Function(String a, String b) onSelect;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: EditorBackgroundPanel._gradients.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, index) {
        final (label, a, b) = EditorBackgroundPanel._gradients[index];
        final selected = a.toUpperCase() == selectedA.toUpperCase() &&
            b.toUpperCase() == selectedB.toUpperCase();
        return GestureDetector(
          onTap: () => onSelect(a, b),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(
                    colors: [_parseHex(a), _parseHex(b)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  border: Border.all(
                    color: selected ? Colors.white : Colors.white24,
                    width: selected ? 2.5 : 1,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

Color _parseHex(String hex) {
  var cleaned = hex.replaceFirst('#', '');
  if (cleaned.length == 6) cleaned = 'FF$cleaned';
  final value = int.tryParse(cleaned, radix: 16) ?? 0xFF000000;
  return Color(value);
}
