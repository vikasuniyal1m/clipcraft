// Text styling panel — compact tabbed controls (Font / Style / Color / More).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/text_layer.dart';
import '../utils/text_fonts.dart';
import 'editor_tool_panel_shell.dart';

enum _TextStyleTab { font, style, color, more }

/// Styling controls for a selected [TextLayer].
class EditorTextStylePanel extends StatefulWidget {
  const EditorTextStylePanel({
    super.key,
    required this.layer,
    required this.onConfirm,
    required this.onBack,
    required this.onFontFamily,
    required this.onFontSize,
    required this.onBold,
    required this.onItalic,
    required this.onUnderline,
    required this.onColor,
    required this.onBackgroundColor,
    required this.onOpacity,
    required this.onStrokeColor,
    required this.onStrokeWidth,
    required this.onShadowEnabled,
    required this.onShadowColor,
    required this.onShadowOpacity,
    required this.onShadowBlur,
    required this.onAlignment,
    this.onEditText,
    this.onDelete,
  });

  final TextLayer layer;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<String> onFontFamily;
  final ValueChanged<int> onFontSize;
  final ValueChanged<bool> onBold;
  final ValueChanged<bool> onItalic;
  final ValueChanged<bool> onUnderline;
  final ValueChanged<String> onColor;
  final ValueChanged<String> onBackgroundColor;
  final ValueChanged<double> onOpacity;
  final ValueChanged<String> onStrokeColor;
  final ValueChanged<int> onStrokeWidth;
  final ValueChanged<bool> onShadowEnabled;
  final ValueChanged<String> onShadowColor;
  final ValueChanged<double> onShadowOpacity;
  final ValueChanged<int> onShadowBlur;
  final ValueChanged<String> onAlignment;
  final VoidCallback? onEditText;
  final VoidCallback? onDelete;

  @override
  State<EditorTextStylePanel> createState() => _EditorTextStylePanelState();
}

class _EditorTextStylePanelState extends State<EditorTextStylePanel> {
  _TextStyleTab _tab = _TextStyleTab.style;

  TextLayer get layer => widget.layer;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return EditorToolPanelShell(
      title: layer.isCaption ? 'Caption Style' : 'Text Style',
      onBack: widget.onBack,
      onConfirm: widget.onConfirm,
      trailingActions: [
        if (widget.onEditText != null)
          IconButton(
            tooltip: 'Edit text',
            visualDensity: VisualDensity.compact,
            onPressed: widget.onEditText,
            icon: Icon(
              Icons.edit_rounded,
              size: 19,
              color: home.actionLabelColor,
            ),
          ),
        if (widget.onDelete != null)
          IconButton(
            tooltip: layer.isCaption ? 'Delete caption' : 'Delete text',
            visualDensity: VisualDensity.compact,
            onPressed: widget.onDelete,
            icon: const Icon(
              Icons.delete_outline_rounded,
              size: 20,
              color: Color(0xFFEF4444),
            ),
          ),
      ],
      height: 162,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: _TextStyleTab.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final tab = _TextStyleTab.values[index];
                final selected = _tab == tab;
                return ChoiceChip(
                  label: Text(
                    switch (tab) {
                      _TextStyleTab.font => 'Font',
                      _TextStyleTab.style => 'Style',
                      _TextStyleTab.color => 'Color',
                      _TextStyleTab.more => 'More',
                    },
                    style: const TextStyle(fontSize: 10),
                  ),
                  selected: selected,
                  onSelected: (_) => setState(() => _tab = tab),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  selectedColor: home.linkTextColor.withValues(alpha: 0.22),
                );
              },
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: switch (_tab) {
                  _TextStyleTab.font => _fontTab(home, context),
                  _TextStyleTab.style => _styleTab(home),
                  _TextStyleTab.color => _colorTab(home, context),
                  _TextStyleTab.more => _moreTab(home, context),
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _fontTab(EditorHomeTheme home, BuildContext context) {
    final families = kEditorTextFontFamilies.contains(layer.fontFamily)
        ? kEditorTextFontFamilies
        : [layer.fontFamily, ...kEditorTextFontFamilies];
    final labelStyle = TextStyle(
      color: home.actionLabelColor.withValues(alpha: 0.85),
      fontSize: 10,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.2,
      shadows: [
        Shadow(
          color: Colors.black.withValues(alpha: 0.12),
          blurRadius: 2,
          offset: const Offset(0, 1),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Font family', style: labelStyle),
        const SizedBox(height: 8),
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: home.pageBackgroundGradientEnd.withValues(alpha: 0.55),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 4,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: layer.fontFamily,
                isExpanded: true,
                isDense: true,
                style: TextStyle(
                  color: home.brandTextColor,
                  fontSize: 13,
                  shadows: [
                    Shadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 2,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                dropdownColor: home.pageBackgroundGradientEnd,
                items: families
                    .map(
                      (family) => DropdownMenuItem(
                        value: family,
                        child: Text(
                          family,
                          style: editorTextFontStyle(
                            fontFamily: family,
                            fontSize: 13,
                            color: home.brandTextColor,
                          ),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) widget.onFontFamily(value);
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text('Size', style: labelStyle),
        const SizedBox(height: 4),
        Row(
          children: [
            Text(
              '${layer.fontSize}',
              style: TextStyle(
                color: home.brandTextColor,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
            Expanded(
              child: SliderTheme(
                data: _sliderTheme(context, home),
                child: Slider(
                  value: layer.fontSize.toDouble(),
                  min: 12,
                  max: 120,
                  divisions: 108,
                  onChanged: (v) => widget.onFontSize(v.round()),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _styleTab(EditorHomeTheme home) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
        _styleToggle(
          icon: Icons.format_bold_rounded,
          isSelected: layer.bold,
          onTap: () => widget.onBold(!layer.bold),
          home: home,
        ),
        const SizedBox(width: 10),
        _styleToggle(
          icon: Icons.format_italic_rounded,
          isSelected: layer.italic,
          onTap: () => widget.onItalic(!layer.italic),
          home: home,
        ),
        const SizedBox(width: 10),
        _styleToggle(
          icon: Icons.format_underlined_rounded,
          isSelected: layer.underline,
          onTap: () => widget.onUnderline(!layer.underline),
          home: home,
        ),
        const SizedBox(width: 16),
        _alignBtn(Icons.format_align_left_rounded, 'left', home),
        const SizedBox(width: 6),
        _alignBtn(Icons.format_align_center_rounded, 'center', home),
        const SizedBox(width: 6),
        _alignBtn(Icons.format_align_right_rounded, 'right', home),
        ],
      ),
    );
  }

  Widget _colorTab(EditorHomeTheme home, BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _colorChip('Text', layer.color, widget.onColor, context),
            const SizedBox(width: 10),
            _colorChip('Bg', layer.backgroundColor, widget.onBackgroundColor, context),
            const SizedBox(width: 10),
            Text(
              '${(layer.opacity * 100).round()}%',
              style: TextStyle(
                color: home.brandTextColor,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            Expanded(
              child: SliderTheme(
                data: _sliderTheme(context, home),
                child: Slider(
                  value: layer.opacity,
                  min: 0,
                  max: 1,
                  divisions: 20,
                  onChanged: widget.onOpacity,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _moreTab(EditorHomeTheme home, BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
          Row(
            children: [
              _colorChip('Stroke', layer.strokeColor, widget.onStrokeColor, context),
              const SizedBox(width: 8),
              Text(
                '${layer.strokeWidth}',
                style: TextStyle(color: home.brandTextColor, fontSize: 11),
              ),
              Expanded(
                child: SliderTheme(
                  data: _sliderTheme(context, home),
                  child: Slider(
                    value: layer.strokeWidth.toDouble(),
                    min: 0,
                    max: 10,
                    divisions: 10,
                    onChanged: (v) => widget.onStrokeWidth(v.round()),
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Text(
                'Shadow',
                style: TextStyle(
                  color: home.actionLabelColor,
                  fontSize: 11,
                ),
              ),
              Switch(
                value: layer.shadowEnabled,
                onChanged: widget.onShadowEnabled,
                activeTrackColor: home.actionVideoColor,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              if (layer.shadowEnabled) ...[
                _colorChip('', layer.shadowColor, widget.onShadowColor, context),
                Expanded(
                  child: SliderTheme(
                    data: _sliderTheme(context, home),
                    child: Slider(
                      value: layer.shadowBlur.toDouble(),
                      min: 0,
                      max: 20,
                      divisions: 20,
                      onChanged: (v) => widget.onShadowBlur(v.round()),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      );
  }

  Widget _colorChip(
    String label,
    String hex,
    ValueChanged<String> onPick,
    BuildContext context,
  ) {
    return GestureDetector(
      onTap: () => _showColorPicker(context, hex, onPick),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label.isNotEmpty) ...[
            Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
            const SizedBox(width: 4),
          ],
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: _parseColor(hex),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.white24),
            ),
          ),
        ],
      ),
    );
  }

  Widget _styleToggle({
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
    required EditorHomeTheme home,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected
              ? home.actionVideoColor
              : Colors.grey.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          icon,
          color: isSelected ? Colors.white : home.brandTextColor,
          size: 20,
        ),
      ),
    );
  }

  Widget _alignBtn(IconData icon, String align, EditorHomeTheme home) {
    final selected = layer.alignment == align;
    return GestureDetector(
      onTap: selected ? null : () => widget.onAlignment(align),
      child: Container(
        width: 34,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? home.actionVideoColor
              : Colors.grey.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          icon,
          color: selected ? Colors.white : home.brandTextColor,
          size: 18,
        ),
      ),
    );
  }

  SliderThemeData _sliderTheme(BuildContext context, EditorHomeTheme home) {
    return SliderTheme.of(context).copyWith(
      activeTrackColor: home.actionVideoColor,
      inactiveTrackColor: home.actionVideoColor.withValues(alpha: 0.22),
      thumbColor: home.actionVideoColor,
      trackHeight: 2.5,
    );
  }

  Color _parseColor(String hexColor) {
    try {
      if (hexColor.startsWith('#') && hexColor.length == 9) {
        final a = int.parse(hexColor.substring(1, 3), radix: 16);
        final r = int.parse(hexColor.substring(3, 5), radix: 16);
        final g = int.parse(hexColor.substring(5, 7), radix: 16);
        final b = int.parse(hexColor.substring(7, 9), radix: 16);
        return Color.fromARGB(a, r, g, b);
      } else if (hexColor.startsWith('#') && hexColor.length == 7) {
        return Color(int.parse(hexColor.substring(1), radix: 16) + 0xFF000000);
      }
      return Colors.transparent;
    } catch (_) {
      return Colors.transparent;
    }
  }

  Future<void> _showColorPicker(
    BuildContext context,
    String currentColor,
    ValueChanged<String> onColorSelected,
  ) async {
    final color = _parseColor(currentColor);
    final picked = await showDialog<Color>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pick a color'),
        content: SingleChildScrollView(
          child: _CompactColorGrid(
            color: color,
            onColorChanged: (c) => Navigator.of(context).pop(c),
          ),
        ),
      ),
    );

    if (picked != null) {
      final a = (picked.a * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
      final r = (picked.r * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
      final g = (picked.g * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
      final b = (picked.b * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
      onColorSelected('#$a$r$g$b');
    }
  }
}

class _CompactColorGrid extends StatelessWidget {
  const _CompactColorGrid({
    required this.color,
    required this.onColorChanged,
  });

  final Color color;
  final ValueChanged<Color> onColorChanged;

  static const _colors = [
    Color(0xFFFFFFFF),
    Color(0xFF000000),
    Color(0xFFFF0000),
    Color(0xFF00FF00),
    Color(0xFF0000FF),
    Color(0xFFFFFF00),
    Color(0xFFFF00FF),
    Color(0xFF00FFFF),
    Color(0xFF808080),
    Color(0xFFFF6B6B),
    Color(0xFF4ECDC4),
    Color(0xFF45B7D1),
    Color(0xFF96CEB4),
    Color(0xFFFFEAA7),
    Color(0xFFDDA0DD),
    Color(0xFF9333EA),
    Color(0xFFF8B500),
    Color(0xFF006400),
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 240,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final c in _colors)
            GestureDetector(
              onTap: () => onColorChanged(c),
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: c,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: c == color ? Colors.white : Colors.white24,
                    width: c == color ? 2 : 1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
