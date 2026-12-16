// Clip-to-clip transition stored on the outgoing [VideoClip].

/// Transition played from this clip into the next (PVE + FFmpeg xfade names).
abstract final class ClipTransitionType {
  static const none = 'none';
  static const dissolve = 'dissolve';
  static const fadeToBlack = 'fadeToBlack';
  static const fadeToWhite = 'fadeToWhite';
  static const slide = 'slide';
  static const push = 'push';
  static const wipe = 'wipe';
  // FFmpeg-only (route export via xfade; PVE falls back to hard cut).
  static const slideRight = 'slideRight';
  static const slideUp = 'slideUp';
  static const slideDown = 'slideDown';
  static const wipeRight = 'wipeRight';
  static const wipeUp = 'wipeUp';
  static const circleOpen = 'circleOpen';
  static const circleClose = 'circleClose';
  static const pixelize = 'pixelize';
  static const distance = 'distance';
  static const diagBl = 'diagBl';
  static const zoomIn = 'zoomIn';
  static const hblur = 'hblur';
  static const squeezeH = 'squeezeH';
  static const squeezeV = 'squeezeV';

  /// Transitions that PVE can render natively.
  static const pveNative = <String>[
    dissolve,
    fadeToBlack,
    fadeToWhite,
    slide,
    push,
    wipe,
  ];

  static const exportable = <String>[
    ...pveNative,
    slideRight,
    slideUp,
    slideDown,
    wipeRight,
    wipeUp,
    circleOpen,
    circleClose,
    pixelize,
    distance,
    diagBl,
    zoomIn,
    hblur,
    squeezeH,
    squeezeV,
  ];

  static bool isExportable(String? type) =>
      type != null && exportable.contains(type);

  /// True when [type] needs the FFmpeg xfade merge path (not in PVE).
  static bool needsFfmpeg(String? type) =>
      type != null &&
      exportable.contains(type) &&
      !pveNative.contains(type);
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
  ClipTransitionOption(id: ClipTransitionType.slide, label: 'Slide L'),
  ClipTransitionOption(id: ClipTransitionType.slideRight, label: 'Slide R'),
  ClipTransitionOption(id: ClipTransitionType.slideUp, label: 'Slide Up'),
  ClipTransitionOption(id: ClipTransitionType.slideDown, label: 'Slide Dn'),
  ClipTransitionOption(id: ClipTransitionType.push, label: 'Push'),
  ClipTransitionOption(id: ClipTransitionType.wipe, label: 'Wipe L'),
  ClipTransitionOption(id: ClipTransitionType.wipeRight, label: 'Wipe R'),
  ClipTransitionOption(id: ClipTransitionType.wipeUp, label: 'Wipe Up'),
  ClipTransitionOption(id: ClipTransitionType.circleOpen, label: 'Circle'),
  ClipTransitionOption(id: ClipTransitionType.circleClose, label: 'Iris'),
  ClipTransitionOption(id: ClipTransitionType.zoomIn, label: 'Zoom'),
  ClipTransitionOption(id: ClipTransitionType.pixelize, label: 'Pixel'),
  ClipTransitionOption(id: ClipTransitionType.distance, label: 'Distance'),
  ClipTransitionOption(id: ClipTransitionType.diagBl, label: 'Diagonal'),
  ClipTransitionOption(id: ClipTransitionType.hblur, label: 'Whip'),
  ClipTransitionOption(id: ClipTransitionType.squeezeH, label: 'Squeeze H'),
  ClipTransitionOption(id: ClipTransitionType.squeezeV, label: 'Squeeze V'),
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
    ClipTransitionType.slideRight => 'slideright',
    ClipTransitionType.slideUp => 'slideup',
    ClipTransitionType.slideDown => 'slidedown',
    ClipTransitionType.push => 'slideleft',
    ClipTransitionType.wipe => 'wipeleft',
    ClipTransitionType.wipeRight => 'wiperight',
    ClipTransitionType.wipeUp => 'wipeup',
    ClipTransitionType.circleOpen => 'circleopen',
    ClipTransitionType.circleClose => 'circleclose',
    ClipTransitionType.pixelize => 'pixelize',
    ClipTransitionType.distance => 'distance',
    ClipTransitionType.diagBl => 'diagbl',
    ClipTransitionType.zoomIn => 'zoomin',
    ClipTransitionType.hblur => 'hblur',
    ClipTransitionType.squeezeH => 'squeezeh',
    ClipTransitionType.squeezeV => 'squeezev',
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
