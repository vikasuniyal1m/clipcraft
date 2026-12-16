// Export configuration for rendered MP4 output.

import 'dart:ui' show Size;

import '../../projects/models/editor_project.dart';

/// Platform-oriented export shortcut (sets resolution + fps defaults).
enum ExportPlatformPreset {
  /// Manual 720/1080 pick — no platform bias.
  custom,

  /// Instagram / TikTok style vertical 1080 @ 30.
  reels,

  /// YouTube Shorts vertical 1080 @ 30.
  shorts,

  /// YouTube landscape-friendly 1080 @ 30 (uses project canvas).
  youtube,

  /// Instagram Stories vertical 1080 @ 30.
  story,
}

/// Labels for [ExportPlatformPreset].
extension ExportPlatformPresetX on ExportPlatformPreset {
  /// Short chip label.
  String get label => switch (this) {
        ExportPlatformPreset.custom => 'Custom',
        ExportPlatformPreset.reels => 'Reels',
        ExportPlatformPreset.shorts => 'Shorts',
        ExportPlatformPreset.youtube => 'YouTube',
        ExportPlatformPreset.story => 'Story',
      };

  /// Default resolution for this preset.
  ExportResolution get resolution => switch (this) {
        ExportPlatformPreset.custom => ExportResolution.p1080,
        _ => ExportResolution.p1080,
      };

  /// Default fps for this preset.
  int get fps => 30;
}

/// Target export resolution preset.
enum ExportResolution {
  /// 720-class output (scaled from canvas preset).
  p720,

  /// Native project canvas resolution (usually 1080-class).
  p1080,

  /// 4K-class output (long edge 3840).
  p2160,
}

/// Export resolution helpers.
extension ExportResolutionX on ExportResolution {
  /// UI label for pickers.
  String get label {
    switch (this) {
      case ExportResolution.p720:
        return '720p';
      case ExportResolution.p1080:
        return '1080p';
      case ExportResolution.p2160:
        return '4K';
    }
  }

  /// Output width/height for [canvas] at this resolution.
  (int width, int height) outputSize(ProjectCanvas canvas) {
    switch (this) {
      case ExportResolution.p1080:
        return (canvas.width, canvas.height);
      case ExportResolution.p720:
        return _scaleLongEdge(canvas, 1280);
      case ExportResolution.p2160:
        return _scaleLongEdge(canvas, 3840);
    }
  }

  static (int, int) _scaleLongEdge(ProjectCanvas canvas, int longEdge) {
    final w = canvas.width;
    final h = canvas.height;
    if (w >= h) {
      final outW = longEdge;
      final outH = (h * outW / w).round().clamp(2, longEdge);
      return (outW, outH.isEven ? outH : outH + 1);
    }
    final outH = longEdge;
    final outW = (w * outH / h).round().clamp(2, longEdge);
    return (outW.isEven ? outW : outW + 1, outH);
  }
}

/// User-facing export options for Step 4.
class ExportSettings {
  /// Creates [ExportSettings].
  const ExportSettings({
    this.resolution = ExportResolution.p1080,
    this.fps = 30,
    this.previewCanvasSize,
    this.platform = ExportPlatformPreset.custom,
    this.exportSrt = false,
    this.watermarkEnabled = false,
    this.watermarkText = 'ClipCraft',
    this.c2paEnabled = false,
    this.preferCloudRender = false,
  });

  /// On-screen canvas size text/stickers were positioned in; lets export
  /// reproduce their placement and size. Null falls back to a typical phone.
  final Size? previewCanvasSize;

  /// Target resolution preset.
  final ExportResolution resolution;

  /// Output frame rate.
  final int fps;

  /// Optional platform shortcut (Reels / Shorts / …).
  final ExportPlatformPreset platform;

  /// When true, also write a sidecar `.srt` from Auto Caption layers.
  final bool exportSrt;

  /// When true, burn a corner watermark into the export.
  final bool watermarkEnabled;

  /// Watermark label (default brand).
  final String watermarkText;

  /// When true, write a C2PA-adjacent provenance sidecar next to the MP4.
  final bool c2paEnabled;

  /// When true, attempt cloud render queue (falls back to device).
  final bool preferCloudRender;

  /// Copy with overrides.
  ExportSettings copyWith({
    ExportResolution? resolution,
    int? fps,
    Size? previewCanvasSize,
    ExportPlatformPreset? platform,
    bool? exportSrt,
    bool? watermarkEnabled,
    String? watermarkText,
    bool? c2paEnabled,
    bool? preferCloudRender,
  }) {
    return ExportSettings(
      resolution: resolution ?? this.resolution,
      fps: fps ?? this.fps,
      previewCanvasSize: previewCanvasSize ?? this.previewCanvasSize,
      platform: platform ?? this.platform,
      exportSrt: exportSrt ?? this.exportSrt,
      watermarkEnabled: watermarkEnabled ?? this.watermarkEnabled,
      watermarkText: watermarkText ?? this.watermarkText,
      c2paEnabled: c2paEnabled ?? this.c2paEnabled,
      preferCloudRender: preferCloudRender ?? this.preferCloudRender,
    );
  }
}

/// Progress payload surfaced to export UI.
class ExportProgress {
  /// Creates [ExportProgress].
  const ExportProgress({
    required this.progress,
    required this.stage,
  });

  /// Value between 0.0 and 1.0.
  final double progress;

  /// Human-readable stage label.
  final String stage;
}

/// Successful export result path + optional gallery save flag.
class ExportResult {
  /// Creates [ExportResult].
  const ExportResult({
    required this.outputPath,
    this.savedToGallery = false,
  });

  /// Absolute path to rendered MP4 in app storage.
  final String outputPath;

  /// Whether [outputPath] was copied to the device gallery.
  final bool savedToGallery;
}
