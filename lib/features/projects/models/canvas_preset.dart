// Canvas aspect presets — create flow + InShot-style editor Canvas tool.

import 'package:flutter/material.dart';

/// Supported canvas / export aspect presets (InShot-style).
enum CanvasPreset {
  /// Fit media in frame (default portrait export box).
  fit,

  /// Square — 1:1.
  square11,

  /// Portrait social — 4:5.
  ratio45,

  /// Vertical — 9:16.
  portrait916,

  /// Horizontal — 16:9.
  landscape169,

  /// Portrait — 3:4.
  ratio34,

  /// Landscape — 4:3.
  ratio43,

  /// Portrait — 2:3.
  ratio23,

  /// Landscape — 3:2.
  ratio32,

  /// Cinema — 2.35:1.
  ratio2351,

  /// Wide — 2:1.
  ratio21,

  /// Tall — 1:2.
  ratio12,
}

/// UI / persistence helpers for [CanvasPreset].
extension CanvasPresetX on CanvasPreset {
  /// Short create-flow presets only (keeps SegmentedButton usable).
  static const List<CanvasPreset> createChoices = [
    CanvasPreset.portrait916,
    CanvasPreset.square11,
    CanvasPreset.landscape169,
  ];

  /// Full InShot Canvas tool list (order matches product UI).
  static const List<CanvasPreset> editorAspects = [
    CanvasPreset.fit,
    CanvasPreset.square11,
    CanvasPreset.ratio45,
    CanvasPreset.portrait916,
    CanvasPreset.landscape169,
    CanvasPreset.ratio34,
    CanvasPreset.ratio43,
    CanvasPreset.ratio23,
    CanvasPreset.ratio32,
    CanvasPreset.ratio2351,
    CanvasPreset.ratio21,
    CanvasPreset.ratio12,
  ];

  /// Tile label under the aspect icon.
  String get label {
    switch (this) {
      case CanvasPreset.fit:
        return 'Fit';
      case CanvasPreset.square11:
        return '1:1';
      case CanvasPreset.ratio45:
        return '4:5';
      case CanvasPreset.portrait916:
        return '9:16';
      case CanvasPreset.landscape169:
        return '16:9';
      case CanvasPreset.ratio34:
        return '3:4';
      case CanvasPreset.ratio43:
        return '4:3';
      case CanvasPreset.ratio23:
        return '2:3';
      case CanvasPreset.ratio32:
        return '3:2';
      case CanvasPreset.ratio2351:
        return '2.35:1';
      case CanvasPreset.ratio21:
        return '2:1';
      case CanvasPreset.ratio12:
        return '1:2';
    }
  }

  /// Export width in pixels (1080-class long edge).
  int get width {
    switch (this) {
      case CanvasPreset.fit:
      case CanvasPreset.square11:
      case CanvasPreset.ratio45:
      case CanvasPreset.portrait916:
      case CanvasPreset.ratio34:
      case CanvasPreset.ratio23:
      case CanvasPreset.ratio12:
        return 1080;
      case CanvasPreset.landscape169:
      case CanvasPreset.ratio43:
      case CanvasPreset.ratio32:
      case CanvasPreset.ratio2351:
      case CanvasPreset.ratio21:
        return 1920;
    }
  }

  /// Export height in pixels.
  int get height {
    switch (this) {
      case CanvasPreset.fit:
        return 1920;
      case CanvasPreset.square11:
        return 1080;
      case CanvasPreset.ratio45:
        return 1350;
      case CanvasPreset.portrait916:
        return 1920;
      case CanvasPreset.landscape169:
        return 1080;
      case CanvasPreset.ratio34:
        return 1440;
      case CanvasPreset.ratio43:
        return 1440;
      case CanvasPreset.ratio23:
        return 1620;
      case CanvasPreset.ratio32:
        return 1280;
      case CanvasPreset.ratio2351:
        return 817;
      case CanvasPreset.ratio21:
        return 960;
      case CanvasPreset.ratio12:
        return 2160;
    }
  }

  /// Serialized value stored in project JSON.
  String get storageKey {
    switch (this) {
      case CanvasPreset.fit:
        return 'fit';
      case CanvasPreset.square11:
        return '1:1';
      case CanvasPreset.ratio45:
        return '4:5';
      case CanvasPreset.portrait916:
        return '9:16';
      case CanvasPreset.landscape169:
        return '16:9';
      case CanvasPreset.ratio34:
        return '3:4';
      case CanvasPreset.ratio43:
        return '4:3';
      case CanvasPreset.ratio23:
        return '2:3';
      case CanvasPreset.ratio32:
        return '3:2';
      case CanvasPreset.ratio2351:
        return '2.35:1';
      case CanvasPreset.ratio21:
        return '2:1';
      case CanvasPreset.ratio12:
        return '1:2';
    }
  }

  /// Icon for the Canvas aspect tile (InShot-style).
  IconData get tileIcon {
    switch (this) {
      case CanvasPreset.fit:
        return Icons.crop_free_rounded;
      case CanvasPreset.square11:
        return Icons.camera_alt_outlined;
      case CanvasPreset.ratio45:
        return Icons.camera_alt_outlined;
      case CanvasPreset.portrait916:
        return Icons.smart_display_outlined;
      case CanvasPreset.landscape169:
        return Icons.play_circle_outline_rounded;
      case CanvasPreset.ratio34:
        return Icons.crop_portrait_rounded;
      case CanvasPreset.ratio43:
        return Icons.crop_landscape_rounded;
      case CanvasPreset.ratio23:
        return Icons.crop_portrait_rounded;
      case CanvasPreset.ratio32:
        return Icons.crop_landscape_rounded;
      case CanvasPreset.ratio2351:
        return Icons.movie_outlined;
      case CanvasPreset.ratio21:
        return Icons.crop_landscape_rounded;
      case CanvasPreset.ratio12:
        return Icons.crop_portrait_rounded;
    }
  }

  /// Relative tile height hint for the scroller (visual only).
  double get tileAspectHint {
    return width / height;
  }

  /// Parses [storageKey] or returns [CanvasPreset.portrait916].
  static CanvasPreset fromStorageKey(String? key) {
    for (final preset in CanvasPreset.values) {
      if (preset.storageKey == key) return preset;
    }
    // Legacy / unknown → vertical.
    return CanvasPreset.portrait916;
  }
}
