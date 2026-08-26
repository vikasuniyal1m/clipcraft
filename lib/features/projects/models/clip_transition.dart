// Clip-to-clip transition stored on the outgoing [VideoClip].

/// Transition played from this clip into the next (PVE-compatible names).
abstract final class ClipTransitionType {
  static const none = 'none';
  static const dissolve = 'dissolve';
  static const fadeToBlack = 'fadeToBlack';
  static const fadeToWhite = 'fadeToWhite';
  static const slide = 'slide';
  static const push = 'push';
  static const wipe = 'wipe';

  static const exportable = <String>[
    dissolve,
    fadeToBlack,
    fadeToWhite,
    slide,
    push,
    wipe,
  ];

  static bool isExportable(String? type) =>
      type != null && exportable.contains(type);
}

/// One option in the Transition tool panel.
class ClipTransitionOption {
  const ClipTransitionOption({
    required this.id,
    required this.label,
  });

  final String id;
  final String label;
}

/// Catalog shown in the editor (ids match [ClipTransitionType]).
const clipTransitionCatalog = <ClipTransitionOption>[
  ClipTransitionOption(id: ClipTransitionType.none, label: 'None'),
  ClipTransitionOption(id: ClipTransitionType.dissolve, label: 'Dissolve'),
  ClipTransitionOption(
    id: ClipTransitionType.fadeToBlack,
    label: 'Fade black',
  ),
  ClipTransitionOption(
    id: ClipTransitionType.fadeToWhite,
    label: 'Fade white',
  ),
  ClipTransitionOption(id: ClipTransitionType.slide, label: 'Slide'),
  ClipTransitionOption(id: ClipTransitionType.push, label: 'Push'),
  ClipTransitionOption(id: ClipTransitionType.wipe, label: 'Wipe'),
];

/// Resolved FFmpeg xfade settings for one clip pair.
class ResolvedClipTransition {
  const ResolvedClipTransition({
    required this.xfadeName,
    required this.durationMs,
  });

  final String xfadeName;
  final int durationMs;

  double get durationSec => durationMs / 1000.0;
}

/// Maps stored type → FFmpeg `xfade=transition=` name.
String? xfadeNameForType(String? type) {
  return switch (type) {
    ClipTransitionType.dissolve => 'fade',
    ClipTransitionType.fadeToBlack => 'fadeblack',
    ClipTransitionType.fadeToWhite => 'fadewhite',
    ClipTransitionType.slide => 'slideleft',
    ClipTransitionType.push => 'slideleft',
    ClipTransitionType.wipe => 'wipeleft',
    _ => null,
  };
}

/// Clamps transition length so both clips still have frames on either side.
int clampTransitionDurationMs({
  required int requestedMs,
  required int outgoingVisibleMs,
  required int incomingVisibleMs,
}) {
  final maxMs = (outgoingVisibleMs < incomingVisibleMs
          ? outgoingVisibleMs
          : incomingVisibleMs) -
      80;
  if (maxMs < 80) return 0;
  var ms = requestedMs;
  if (ms < 80) ms = 80;
  if (ms > 2000) ms = 2000;
  if (ms > maxMs) ms = maxMs;
  return ms;
}

/// Builds a two-input xfade + acrossfade filter_complex.
///
/// [offsetSec] is when the transition starts on the outgoing (current) clip:
/// `currentDurationSec - transitionDurationSec`.
String buildXfadeFilterComplex({
  required String xfadeName,
  required double durationSec,
  required double offsetSec,
}) {
  final d = durationSec.toStringAsFixed(3);
  final o = offsetSec.toStringAsFixed(3);
  return '[0:v][1:v]xfade=transition=$xfadeName:duration=$d:offset=$o[v];'
      '[0:a][1:a]acrossfade=d=$d[a]';
}
