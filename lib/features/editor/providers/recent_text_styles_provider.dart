// Recent text style snapshots for quick re-apply in the editor.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../projects/models/text_layer.dart';

/// Style-only snapshot of a [TextLayer] (no timeline / transform).
class TextStyleSnapshot {
  const TextStyleSnapshot({
    required this.fontFamily,
    required this.fontSize,
    required this.bold,
    required this.italic,
    required this.underline,
    required this.color,
    required this.backgroundColor,
    required this.opacity,
    required this.strokeColor,
    required this.strokeWidth,
    required this.shadowEnabled,
    required this.shadowColor,
    required this.shadowOpacity,
    required this.shadowBlur,
    required this.alignment,
  });

  factory TextStyleSnapshot.fromLayer(TextLayer layer) {
    return TextStyleSnapshot(
      fontFamily: layer.fontFamily,
      fontSize: layer.fontSize,
      bold: layer.bold,
      italic: layer.italic,
      underline: layer.underline,
      color: layer.color,
      backgroundColor: layer.backgroundColor,
      opacity: layer.opacity,
      strokeColor: layer.strokeColor,
      strokeWidth: layer.strokeWidth,
      shadowEnabled: layer.shadowEnabled,
      shadowColor: layer.shadowColor,
      shadowOpacity: layer.shadowOpacity,
      shadowBlur: layer.shadowBlur,
      alignment: layer.alignment,
    );
  }

  final String fontFamily;
  final int fontSize;
  final bool bold;
  final bool italic;
  final bool underline;
  final String color;
  final String backgroundColor;
  final double opacity;
  final String strokeColor;
  final int strokeWidth;
  final bool shadowEnabled;
  final String shadowColor;
  final double shadowOpacity;
  final int shadowBlur;
  final String alignment;

  TextLayer applyTo(TextLayer layer) {
    return layer.copyWith(
      fontFamily: fontFamily,
      fontSize: fontSize,
      bold: bold,
      italic: italic,
      underline: underline,
      color: color,
      backgroundColor: backgroundColor,
      opacity: opacity,
      strokeColor: strokeColor,
      strokeWidth: strokeWidth,
      shadowEnabled: shadowEnabled,
      shadowColor: shadowColor,
      shadowOpacity: shadowOpacity,
      shadowBlur: shadowBlur,
      alignment: alignment,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is TextStyleSnapshot &&
        other.fontFamily == fontFamily &&
        other.fontSize == fontSize &&
        other.bold == bold &&
        other.italic == italic &&
        other.underline == underline &&
        other.color == color &&
        other.backgroundColor == backgroundColor &&
        other.opacity == opacity &&
        other.strokeColor == strokeColor &&
        other.strokeWidth == strokeWidth &&
        other.shadowEnabled == shadowEnabled &&
        other.shadowColor == shadowColor &&
        other.shadowOpacity == shadowOpacity &&
        other.shadowBlur == shadowBlur &&
        other.alignment == alignment;
  }

  @override
  int get hashCode => Object.hash(
        fontFamily,
        fontSize,
        bold,
        italic,
        underline,
        color,
        backgroundColor,
        opacity,
        strokeColor,
        strokeWidth,
        shadowEnabled,
        shadowColor,
        shadowOpacity,
        shadowBlur,
        alignment,
      );
}

/// Built-in text style templates (presets).
const List<({String name, TextStyleSnapshot style})> kTextStyleTemplates = [
  (
    name: 'Title',
    style: TextStyleSnapshot(
      fontFamily: 'Montserrat',
      fontSize: 42,
      bold: true,
      italic: false,
      underline: false,
      color: '#FFFFFFFF',
      backgroundColor: '#00000000',
      opacity: 1,
      strokeColor: '#FF000000',
      strokeWidth: 2,
      shadowEnabled: true,
      shadowColor: '#80000000',
      shadowOpacity: 0.55,
      shadowBlur: 8,
      alignment: 'center',
    ),
  ),
  (
    name: 'Subtitle',
    style: TextStyleSnapshot(
      fontFamily: 'Open Sans',
      fontSize: 28,
      bold: false,
      italic: false,
      underline: false,
      color: '#FFFFFFFF',
      backgroundColor: '#99000000',
      opacity: 1,
      strokeColor: '#00000000',
      strokeWidth: 0,
      shadowEnabled: false,
      shadowColor: '#80000000',
      shadowOpacity: 0.5,
      shadowBlur: 4,
      alignment: 'center',
    ),
  ),
  (
    name: 'Caption',
    style: TextStyleSnapshot(
      fontFamily: 'Roboto',
      fontSize: 20,
      bold: false,
      italic: false,
      underline: false,
      color: '#FFFFFFFF',
      backgroundColor: '#CC000000',
      opacity: 1,
      strokeColor: '#00000000',
      strokeWidth: 0,
      shadowEnabled: false,
      shadowColor: '#80000000',
      shadowOpacity: 0.5,
      shadowBlur: 4,
      alignment: 'center',
    ),
  ),
  (
    name: 'Script',
    style: TextStyleSnapshot(
      fontFamily: 'Dancing Script',
      fontSize: 36,
      bold: false,
      italic: false,
      underline: false,
      color: '#FFFFEAA7',
      backgroundColor: '#00000000',
      opacity: 1,
      strokeColor: '#00000000',
      strokeWidth: 0,
      shadowEnabled: true,
      shadowColor: '#FF000000',
      shadowOpacity: 0.6,
      shadowBlur: 6,
      alignment: 'center',
    ),
  ),
  (
    name: 'Bold Pop',
    style: TextStyleSnapshot(
      fontFamily: 'Oswald',
      fontSize: 40,
      bold: true,
      italic: false,
      underline: false,
      color: '#FFFF6B6B',
      backgroundColor: '#00000000',
      opacity: 1,
      strokeColor: '#FFFFFFFF',
      strokeWidth: 3,
      shadowEnabled: true,
      shadowColor: '#FF000000',
      shadowOpacity: 0.7,
      shadowBlur: 4,
      alignment: 'center',
    ),
  ),
];

const int _kMaxRecentStyles = 8;

/// Session-scoped recent text styles (newest first).
final recentTextStylesProvider =
    StateNotifierProvider<RecentTextStylesNotifier, List<TextStyleSnapshot>>(
  (ref) => RecentTextStylesNotifier(),
);

/// Keeps a short MRU list of text style snapshots.
class RecentTextStylesNotifier extends StateNotifier<List<TextStyleSnapshot>> {
  RecentTextStylesNotifier() : super(const []);

  /// Pushes [snapshot] to the front, de-duped, capped at [_kMaxRecentStyles].
  void remember(TextStyleSnapshot snapshot) {
    final next = <TextStyleSnapshot>[
      snapshot,
      ...state.where((s) => s != snapshot),
    ];
    if (next.length > _kMaxRecentStyles) {
      state = next.sublist(0, _kMaxRecentStyles);
    } else {
      state = next;
    }
  }
}
