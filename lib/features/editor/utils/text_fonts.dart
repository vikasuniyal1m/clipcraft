// Shared text font catalog + Google Fonts style helpers.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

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

/// Returns a [TextStyle] for [fontFamily] using Google Fonts when available.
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
  TextStyle base;
  try {
    base = GoogleFonts.getFont(
      fontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
      color: color,
      decoration: decoration,
      decorationColor: decorationColor,
      shadows: shadows,
    );
  } catch (_) {
    base = TextStyle(
      fontFamily: fontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      fontStyle: fontStyle,
      color: color,
      decoration: decoration,
      decorationColor: decorationColor,
      shadows: shadows,
    );
  }
  if (foreground != null) {
    return base.copyWith(foreground: foreground, color: null);
  }
  return base;
}

/// Best-effort load of [fontFamily] before export rasterization.
Future<void> ensureEditorFontLoaded(String fontFamily) async {
  try {
    final style = GoogleFonts.getFont(fontFamily);
    await GoogleFonts.pendingFonts([style]).timeout(
      const Duration(seconds: 3),
      onTimeout: () => <void>[],
    );
  } catch (_) {
    // Offline / test environments fall back to the platform default.
  }
}

/// Font family (+ fallbacks) for `dart:ui` paragraph painting / export.
({String? fontFamily, List<String>? fontFamilyFallback}) editorUiFontFamily(
  String fontFamily,
) {
  try {
    final style = GoogleFonts.getFont(fontFamily);
    return (
      fontFamily: style.fontFamily,
      fontFamilyFallback: style.fontFamilyFallback,
    );
  } catch (_) {
    return (fontFamily: fontFamily, fontFamilyFallback: const ['Roboto']);
  }
}
