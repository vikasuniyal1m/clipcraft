// Shared text font catalog + style helpers (Google Fonts, cached on device).

import 'dart:io' show Platform;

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

const _systemFamily = 'Roboto';

String _safeFontFamily(String fontFamily) {
  final value = fontFamily.trim();
  return value.isEmpty ? _systemFamily : value;
}

/// Roboto ships with Android; everything else comes from Google Fonts. Unit
/// tests skip the network fetch.
bool _usesGoogleFonts(String family) =>
    family != _systemFamily && !Platform.environment.containsKey('FLUTTER_TEST');

/// Returns a [TextStyle] using [fontFamily]; the font downloads once on first
/// use and is cached, showing Roboto until then.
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
  final family = _safeFontFamily(fontFamily);
  final base = TextStyle(
    fontSize: fontSize,
    fontWeight: fontWeight,
    fontStyle: fontStyle,
    color: foreground == null ? color : null,
    foreground: foreground,
    decoration: decoration,
    decorationColor: decorationColor,
    shadows: shadows,
  );
  if (_usesGoogleFonts(family)) {
    try {
      return GoogleFonts.getFont(family, textStyle: base);
    } catch (_) {
      // Unknown family: fall through to the system font.
    }
  }
  return base.copyWith(fontFamily: _systemFamily);
}

/// Downloads (if needed) the font a rasterized text layer will use, so the
/// exported video shows the same font as the preview.
Future<void> ensureEditorFontLoaded(
  String fontFamily, {
  FontWeight? weight,
  FontStyle? style,
}) async {
  final family = _safeFontFamily(fontFamily);
  if (!_usesGoogleFonts(family)) return;
  try {
    final font = GoogleFonts.getFont(
      family,
      fontWeight: weight ?? FontWeight.w400,
      fontStyle: style ?? FontStyle.normal,
    );
    await GoogleFonts.pendingFonts([font]);
  } catch (_) {
    // Offline / unknown family: export falls back to Roboto.
  }
}

/// Font family (+ fallbacks) for `dart:ui` paragraph painting / export.
({String? fontFamily, List<String>? fontFamilyFallback}) editorUiFontFamily(
  String fontFamily, {
  FontWeight? weight,
  FontStyle? style,
}) {
  final family = _safeFontFamily(fontFamily);
  if (_usesGoogleFonts(family)) {
    try {
      final name = GoogleFonts.getFont(
        family,
        fontWeight: weight ?? FontWeight.w400,
        fontStyle: style ?? FontStyle.normal,
      ).fontFamily;
      return (fontFamily: name, fontFamilyFallback: const [_systemFamily]);
    } catch (_) {
      // Fall through to the system font.
    }
  }
  return (fontFamily: _systemFamily, fontFamilyFallback: const [_systemFamily]);
}
