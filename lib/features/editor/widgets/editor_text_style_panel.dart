// Text styling panel — Font, Style, Color, Outline, Shadow, Alignment controls.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/text_layer.dart';
import '../utils/text_fonts.dart';
import 'editor_tool_panel_shell.dart';

/// Styling controls for a selected [TextLayer].
class EditorTextStylePanel extends StatelessWidget {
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

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return EditorToolPanelShell(
      title: 'Text Style',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 268,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildSectionHeader('FONT'),
              _buildFontFamilyRow(home, context),
              const SizedBox(height: 8),
              _buildFontSizeRow(home, context),
              const SizedBox(height: 16),
              
              _buildSectionHeader('STYLE'),
              _buildStyleRow(home),
              const SizedBox(height: 16),
              
              _buildSectionHeader('COLOR'),
              _buildColorRow(home, context),
              const SizedBox(height: 8),
              _buildBackgroundColorRow(home, context),
              const SizedBox(height: 8),
              _buildOpacityRow(home, context),
              const SizedBox(height: 16),
              
              _buildSectionHeader('OUTLINE'),
              _buildStrokeColorRow(home, context),
              const SizedBox(height: 8),
              _buildStrokeWidthRow(home, context),
              const SizedBox(height: 16),
              
              _buildSectionHeader('SHADOW'),
              _buildShadowEnabledRow(home),
              if (layer.shadowEnabled) ...[
                const SizedBox(height: 8),
                _buildShadowColorRow(home, context),
                const SizedBox(height: 8),
                _buildShadowOpacityRow(home, context),
                const SizedBox(height: 8),
                _buildShadowBlurRow(home, context),
              ],
              const SizedBox(height: 16),
              
              _buildSectionHeader('ALIGNMENT'),
              _buildAlignmentRow(home),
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

  Widget _buildFontFamilyRow(EditorHomeTheme home, BuildContext context) {
    final families = kEditorTextFontFamilies.contains(layer.fontFamily)
        ? kEditorTextFontFamilies
        : [layer.fontFamily, ...kEditorTextFontFamilies];
    return DropdownButtonHideUnderline(
      child: DropdownButton<String>(
        value: layer.fontFamily,
        isExpanded: true,
        style: TextStyle(
          color: home.brandTextColor,
          fontSize: 14,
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
                    fontSize: 14,
                    color: home.brandTextColor,
                  ),
                ),
              ),
            )
            .toList(),
        onChanged: (value) {
          if (value != null) onFontFamily(value);
        },
      ),
    );
  }

  Widget _buildFontSizeRow(EditorHomeTheme home, BuildContext context) {
    return Row(
      children: [
        Text(
          '${layer.fontSize}px',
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
              value: layer.fontSize.toDouble(),
              min: 12,
              max: 120,
              divisions: 108,
              onChanged: (value) => onFontSize(value.round()),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStyleRow(EditorHomeTheme home) {
    return Row(
      children: [
        _buildStyleToggle(
          icon: Icons.format_bold_rounded,
          isSelected: layer.bold,
          onTap: () => onBold(!layer.bold),
          home: home,
        ),
        const SizedBox(width: 12),
        _buildStyleToggle(
          icon: Icons.format_italic_rounded,
          isSelected: layer.italic,
          onTap: () => onItalic(!layer.italic),
          home: home,
        ),
        const SizedBox(width: 12),
        _buildStyleToggle(
          icon: Icons.format_underlined_rounded,
          isSelected: layer.underline,
          onTap: () => onUnderline(!layer.underline),
          home: home,
        ),
      ],
    );
  }

  Widget _buildStyleToggle({
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
    required EditorHomeTheme home,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isSelected ? home.actionVideoColor : Colors.grey.withValues(alpha: 0.2),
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

  Widget _buildColorRow(EditorHomeTheme home, BuildContext context) {
    return Row(
      children: [
        const Text('Text', style: TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(width: 8),
        Expanded(
          child: GestureDetector(
            onTap: () => _showColorPicker(context, layer.color, onColor),
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: _parseColor(layer.color),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBackgroundColorRow(EditorHomeTheme home, BuildContext context) {
    return Row(
      children: [
        const Text('Background', style: TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(width: 8),
        Expanded(
          child: GestureDetector(
            onTap: () => _showColorPicker(context, layer.backgroundColor, onBackgroundColor),
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: _parseColor(layer.backgroundColor),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
              ),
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

  Widget _buildStrokeColorRow(EditorHomeTheme home, BuildContext context) {
    return Row(
      children: [
        const Text('Stroke', style: TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(width: 8),
        Expanded(
          child: GestureDetector(
            onTap: () => _showColorPicker(context, layer.strokeColor, onStrokeColor),
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: _parseColor(layer.strokeColor),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStrokeWidthRow(EditorHomeTheme home, BuildContext context) {
    return Row(
      children: [
        Text(
          '${layer.strokeWidth}px',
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
              value: layer.strokeWidth.toDouble(),
              min: 0,
              max: 10,
              divisions: 10,
              onChanged: (value) => onStrokeWidth(value.round()),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildShadowEnabledRow(EditorHomeTheme home) {
    return Row(
      children: [
        const Text('Enable Shadow', style: TextStyle(fontSize: 12, color: Colors.grey)),
        const Spacer(),
        Switch(
          value: layer.shadowEnabled,
          onChanged: onShadowEnabled,
          activeTrackColor: home.actionVideoColor,
        ),
      ],
    );
  }

  Widget _buildShadowColorRow(EditorHomeTheme home, BuildContext context) {
    return Row(
      children: [
        const Text('Shadow Color', style: TextStyle(fontSize: 12, color: Colors.grey)),
        const SizedBox(width: 8),
        Expanded(
          child: GestureDetector(
            onTap: () => _showColorPicker(context, layer.shadowColor, onShadowColor),
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: _parseColor(layer.shadowColor),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildShadowOpacityRow(EditorHomeTheme home, BuildContext context) {
    return Row(
      children: [
        Text(
          '${(layer.shadowOpacity * 100).round()}%',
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
              value: layer.shadowOpacity,
              min: 0.0,
              max: 1.0,
              divisions: 100,
              onChanged: onShadowOpacity,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildShadowBlurRow(EditorHomeTheme home, BuildContext context) {
    return Row(
      children: [
        Text(
          '${layer.shadowBlur}px',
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
              value: layer.shadowBlur.toDouble(),
              min: 0,
              max: 20,
              divisions: 20,
              onChanged: (value) => onShadowBlur(value.round()),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAlignmentRow(EditorHomeTheme home) {
    return Row(
      children: [
        _buildAlignmentButton(
          icon: Icons.format_align_left_rounded,
          isSelected: layer.alignment == 'left',
          onTap: () => onAlignment('left'),
          home: home,
        ),
        const SizedBox(width: 8),
        _buildAlignmentButton(
          icon: Icons.format_align_center_rounded,
          isSelected: layer.alignment == 'center',
          onTap: () => onAlignment('center'),
          home: home,
        ),
        const SizedBox(width: 8),
        _buildAlignmentButton(
          icon: Icons.format_align_right_rounded,
          isSelected: layer.alignment == 'right',
          onTap: () => onAlignment('right'),
          home: home,
        ),
      ],
    );
  }

  Widget _buildAlignmentButton({
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
    required EditorHomeTheme home,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? home.actionVideoColor : Colors.grey.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(
            icon,
            color: isSelected ? Colors.white : home.brandTextColor,
            size: 20,
          ),
        ),
      ),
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
          child: ColorPicker(
            color: color,
            onColorChanged: (color) => Navigator.of(context).pop(color),
          ),
        ),
      ),
    );

    if (picked != null) {
      final alpha = (picked.a * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
      final red = (picked.r * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
      final green = (picked.g * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
      final blue = (picked.b * 255.0).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
      onColorSelected('#$alpha$red$green$blue');
    }
  }
}

class ColorPicker extends StatelessWidget {
  const ColorPicker({
    super.key,
    required this.color,
    required this.onColorChanged,
  });

  final Color color;
  final ValueChanged<Color> onColorChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 300,
      height: 300,
      child: GridView.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 8,
          crossAxisSpacing: 4,
          mainAxisSpacing: 4,
        ),
        itemCount: _predefinedColors.length,
        itemBuilder: (context, index) {
          final c = _predefinedColors[index];
          return GestureDetector(
            onTap: () => onColorChanged(c),
            child: Container(
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: c == color ? Colors.white : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static const List<Color> _predefinedColors = [
    Color(0xFFFFFFFF),
    Color(0xFF000000),
    Color(0xFFFF0000),
    Color(0xFF00FF00),
    Color(0xFF0000FF),
    Color(0xFFFFFF00),
    Color(0xFFFF00FF),
    Color(0xFF00FFFF),
    Color(0xFF808080),
    Color(0xFF800000),
    Color(0xFF008000),
    Color(0xFF000080),
    Color(0xFF808000),
    Color(0xFF800080),
    Color(0xFF008080),
    Color(0xFFC0C0C0),
    Color(0xFF800000),
    Color(0xFFFF6B6B),
    Color(0xFF4ECDC4),
    Color(0xFF45B7D1),
    Color(0xFF96CEB4),
    Color(0xFFFFEAA7),
    Color(0xFFDDA0DD),
    Color(0xFF98D8C8),
    Color(0xFFF7DC6F),
    Color(0xFFBB8FCE),
    Color(0xFF85C1E9),
    Color(0xFFF8B500),
    Color(0xFF006400),
    Color(0xFF8B0000),
    Color(0xFF00008B),
  ];
}
