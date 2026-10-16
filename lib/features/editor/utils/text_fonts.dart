// Shared text font catalog + offline-safe style helpers.

import 'package:flutter/material.dart';

/// Font families offered in the text style / fonts UI.
const List<String> kEditorTextFontFamilies = [
  'Roboto',
  'Open Sans',
  'Lato',
  'Montserrat',
  'Oswald',
  'Playfair Display',
  'Dancing Script',
  'Pacifico',
];

String _safeFontFamily(String fontFamily) {
  final value = fontFamily.trim();
  return value.isEmpty ? 'Roboto' : value;
}

/// Returns a [TextStyle] for [fontFamily] without triggering remote font loads.
TextStyle editorTextFontStyle({
  required String fontFamily,
  double? fontSize,
  FontWeight? fontWeight,
  FontStyle? fontStyle,
  Color? color,
  TextDecoration? decoration,
  Color? decorationColor,
  List<Shadow>? shadows,
  Paint? foreground,
}) {
  final base = TextStyle(
    fontFamily: _safeFontFamily(fontFamily),
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    color: color,
    decoration: decoration,
    decorationColor: decorationColor,
    shadows: shadows,
  );
  if (foreground != null) {
    return base.copyWith(foreground: foreground, color: null);
  }
  return base;
}

/// Best-effort load of [fontFamily] before export rasterization.
Future<void> ensureEditorFontLoaded(String fontFamily) async {
  // Keep export deterministic and offline-safe; no remote font fetches.
  _safeFontFamily(fontFamily);
}

/// Font family (+ fallbacks) for `dart:ui` paragraph painting / export.
({String? fontFamily, List<String>? fontFamilyFallback}) editorUiFontFamily(
  String fontFamily,
) {
  final safe = _safeFontFamily(fontFamily);
  return (fontFamily: safe, fontFamilyFallback: const ['Roboto']);
}
