// Lightweight sheets for Recent Styles / Fonts / Templates.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../providers/recent_text_styles_provider.dart';
import '../utils/text_fonts.dart';

Widget _sheetScaffold({
  required BuildContext context,
  required EditorHomeTheme home,
  required String title,
  required int itemCount,
  required NullableIndexedWidgetBuilder itemBuilder,
}) {
  return SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Column(
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: home.actionLabelColor.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    style: TextStyle(
                      color: home.brandTextColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.only(bottom: 12),
              itemCount: itemCount,
              itemBuilder: itemBuilder,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Picks a font family; returns the family name or null if cancelled.
Future<String?> showEditorTextFontsSheet(BuildContext context) {
  final home = context.editorHomeTheme;
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: home.createCardColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (context) {
      return _sheetScaffold(
        context: context,
        home: home,
        title: 'Fonts',
        itemCount: kEditorTextFontFamilies.length,
        itemBuilder: (context, index) {
          final family = kEditorTextFontFamilies[index];
          return ListTile(
            title: Text(
              family,
              style: editorTextFontStyle(
                fontFamily: family,
                fontSize: 18,
                color: home.brandTextColor,
              ),
            ),
            onTap: () => Navigator.of(context).pop(family),
          );
        },
      );
    },
  );
}

/// Picks a recent style snapshot.
Future<TextStyleSnapshot?> showEditorRecentStylesSheet(
  BuildContext context, {
  required List<TextStyleSnapshot> recent,
}) {
  final home = context.editorHomeTheme;
  return showModalBottomSheet<TextStyleSnapshot>(
    context: context,
    isScrollControlled: true,
    backgroundColor: home.createCardColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (context) {
      if (recent.isEmpty) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'No recent styles yet. Style some text first.',
              textAlign: TextAlign.center,
              style: TextStyle(color: home.actionLabelColor, fontSize: 14),
            ),
          ),
        );
      }
      return _sheetScaffold(
        context: context,
        home: home,
        title: 'Recent Styles',
        itemCount: recent.length,
        itemBuilder: (context, index) {
          final snap = recent[index];
          return ListTile(
            title: Text(
              'Aa Bb Cc',
              style: editorTextFontStyle(
                fontFamily: snap.fontFamily,
                fontSize: 20,
                fontWeight: snap.bold ? FontWeight.w700 : FontWeight.w400,
                fontStyle: snap.italic ? FontStyle.italic : FontStyle.normal,
                color: _parseHex(snap.color),
              ),
            ),
            subtitle: Text(
              '${snap.fontFamily} · ${snap.fontSize}px',
              style: TextStyle(
                color: home.actionLabelColor,
                fontSize: 12,
              ),
            ),
            onTap: () => Navigator.of(context).pop(snap),
          );
        },
      );
    },
  );
}

/// Picks a built-in template style.
Future<TextStyleSnapshot?> showEditorTextTemplatesSheet(BuildContext context) {
  final home = context.editorHomeTheme;
  return showModalBottomSheet<TextStyleSnapshot>(
    context: context,
    isScrollControlled: true,
    backgroundColor: home.createCardColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (context) {
      return _sheetScaffold(
        context: context,
        home: home,
        title: 'Templates',
        itemCount: kTextStyleTemplates.length,
        itemBuilder: (context, index) {
          final entry = kTextStyleTemplates[index];
          final snap = entry.style;
          return ListTile(
            title: Text(
              entry.name,
              style: editorTextFontStyle(
                fontFamily: snap.fontFamily,
                fontSize: 18,
                fontWeight: snap.bold ? FontWeight.w700 : FontWeight.w400,
                color: _parseHex(snap.color),
              ),
            ),
            subtitle: Text(
              '${snap.fontFamily} · ${snap.fontSize}px',
              style: TextStyle(
                color: home.actionLabelColor,
                fontSize: 12,
              ),
            ),
            onTap: () => Navigator.of(context).pop(snap),
          );
        },
      );
    },
  );
}

Color _parseHex(String hexColor) {
  try {
    if (hexColor.startsWith('#') && hexColor.length == 9) {
      final a = int.parse(hexColor.substring(1, 3), radix: 16);
      final r = int.parse(hexColor.substring(3, 5), radix: 16);
      final g = int.parse(hexColor.substring(5, 7), radix: 16);
      final b = int.parse(hexColor.substring(7, 9), radix: 16);
      return Color.fromARGB(a, r, g, b);
    }
    if (hexColor.startsWith('#') && hexColor.length == 7) {
      return Color(int.parse(hexColor.substring(1), radix: 16) + 0xFF000000);
    }
  } catch (_) {}
  return Colors.white;
}
