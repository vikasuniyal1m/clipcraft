// One-tap intro / outro text packs for the timeline.

import '../../projects/models/editor_project.dart';
import '../../projects/models/text_layer.dart';

/// Placement of a pack relative to the project timeline.
enum IntroOutroKind {
  /// Layers start at timeline 0.
  intro,

  /// Layers sit near the end of the timeline.
  outro,
}

/// A canned intro/outro template that expands into [TextLayer]s.
class IntroOutroPack {
  /// Creates a pack definition.
  const IntroOutroPack({
    required this.id,
    required this.label,
    required this.kind,
    required this.subtitle,
    required this.build,
  });

  /// Stable id (`reels_hook`, `subscribe_end`, …).
  final String id;

  /// Chip / tile title.
  final String label;

  /// Intro vs outro placement.
  final IntroOutroKind kind;

  /// One-line hint under the title.
  final String subtitle;

  /// Builds layers for [project] (uses [project.name] / duration).
  final List<TextLayer> Function(EditorProject project) build;
}

TextLayer _layer({
  required String text,
  required int startMs,
  required int durationMs,
  double y = -0.18,
  int fontSize = 36,
  String color = '#FFFFFFFF',
  String backgroundColor = '#00000000',
  String strokeColor = '#FF000000',
  int strokeWidth = 2,
  String inAnimation = 'pop',
  String outAnimation = 'fade',
  bool bold = true,
  String fontFamily = 'Montserrat',
}) {
  return TextLayer(
    id: TextLayer.newId(),
    text: text,
    timelineStartMs: startMs < 0 ? 0 : startMs,
    durationMs: durationMs.clamp(800, 12000),
    x: 0,
    y: y,
    scale: 1,
    color: color,
    fontSize: fontSize,
    fontFamily: fontFamily,
    bold: bold,
    backgroundColor: backgroundColor,
    strokeColor: strokeColor,
    strokeWidth: strokeWidth,
    shadowEnabled: true,
    shadowColor: '#CC000000',
    shadowOpacity: 0.55,
    shadowBlur: 8,
    alignment: 'center',
    inAnimation: inAnimation,
    inAnimationDurationMs: 450,
    outAnimation: outAnimation,
    outAnimationDurationMs: 350,
  );
}

int _outroStart(EditorProject project, int durationMs) {
  final end = project.timelineDurationMs;
  if (end <= 0) return 0;
  final start = end - durationMs;
  return start < 0 ? 0 : start;
}

/// Built-in intro / outro packs (text-only, no asset download).
final List<IntroOutroPack> kIntroOutroPacks = [
  IntroOutroPack(
    id: 'reels_hook',
    label: 'Reels Hook',
    kind: IntroOutroKind.intro,
    subtitle: 'Cold-open title at 0:00',
    build: (project) {
      final title = project.name.trim().isEmpty ? 'Watch this' : project.name;
      return [
        _layer(
          text: title,
          startMs: 0,
          durationMs: 2200,
          y: -0.12,
          fontSize: 40,
          inAnimation: 'pop',
          color: '#FFFFFFFF',
          strokeColor: '#FF111111',
          strokeWidth: 3,
        ),
        _layer(
          text: 'Wait for it…',
          startMs: 400,
          durationMs: 1800,
          y: 0.22,
          fontSize: 22,
          bold: false,
          fontFamily: 'Open Sans',
          backgroundColor: '#99000000',
          strokeWidth: 0,
          inAnimation: 'slideUp',
        ),
      ];
    },
  ),
  IntroOutroPack(
    id: 'title_card',
    label: 'Title Card',
    kind: IntroOutroKind.intro,
    subtitle: 'Centered branded open',
    build: (project) {
      final title = project.name.trim().isEmpty ? 'My Video' : project.name;
      return [
        _layer(
          text: title,
          startMs: 0,
          durationMs: 2800,
          y: 0,
          fontSize: 44,
          fontFamily: 'Oswald',
          color: '#FFFFEAA7',
          strokeColor: '#FF000000',
          strokeWidth: 2,
          inAnimation: 'zoom',
        ),
      ];
    },
  ),
  IntroOutroPack(
    id: 'subscribe_end',
    label: 'Subscribe',
    kind: IntroOutroKind.outro,
    subtitle: 'End screen CTA',
    build: (project) {
      const dur = 3000;
      final start = _outroStart(project, dur);
      return [
        _layer(
          text: 'Thanks for watching',
          startMs: start,
          durationMs: dur,
          y: -0.16,
          fontSize: 32,
          inAnimation: 'fade',
        ),
        _layer(
          text: 'Subscribe · Follow',
          startMs: start + 350,
          durationMs: dur - 350,
          y: 0.2,
          fontSize: 26,
          color: '#FFFF6B6B',
          strokeColor: '#FFFFFFFF',
          strokeWidth: 2,
          fontFamily: 'Oswald',
          inAnimation: 'pop',
        ),
      ];
    },
  ),
  IntroOutroPack(
    id: 'logo_end',
    label: 'Logo End',
    kind: IntroOutroKind.outro,
    subtitle: 'Brand lockup at the end',
    build: (project) {
      const dur = 2600;
      final start = _outroStart(project, dur);
      final brand = project.name.trim().isEmpty ? 'ClipCraft' : project.name;
      return [
        _layer(
          text: brand,
          startMs: start,
          durationMs: dur,
          y: 0,
          fontSize: 38,
          fontFamily: 'Montserrat',
          color: '#FFFFFFFF',
          backgroundColor: '#66000000',
          inAnimation: 'zoom',
          outAnimation: 'fade',
        ),
      ];
    },
  ),
];
