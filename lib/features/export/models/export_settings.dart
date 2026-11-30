// Export configuration for rendered MP4 output.

import 'dart:ui' show Size;

import '../../projects/models/editor_project.dart';

/// Target export resolution preset.
enum ExportResolution {
  /// 720-class output (scaled from canvas preset).
  p720,

  /// Native project canvas resolution (usually 1080-class).
  p1080,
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
    }
  }

  /// Output width/height for [canvas] at this resolution.
  (int width, int height) outputSize(ProjectCanvas canvas) {
    switch (this) {
      case ExportResolution.p1080:
        return (canvas.width, canvas.height);
      case ExportResolution.p720:
        // Preserve aspect: scale so the longer edge is 720-class.
        final w = canvas.width;
        final h = canvas.height;
        if (w >= h) {
          const outW = 1280;
          final outH = (h * outW / w).round().clamp(2, 1280);
          return (outW, outH.isEven ? outH : outH + 1);
        }
        const outH = 1280;
        final outW = (w * outH / h).round().clamp(2, 1280);
        return (outW.isEven ? outW : outW + 1, outH);
    }
  }
}

/// User-facing export options for Step 4.
class ExportSettings {
  /// Creates [ExportSettings].
  const ExportSettings({
    this.resolution = ExportResolution.p1080,
    this.fps = 30,
    this.previewCanvasSize,
  });

  /// On-screen canvas size text/stickers were positioned in; lets export
  /// reproduce their placement and size. Null falls back to a typical phone.
  final Size? previewCanvasSize;

  /// Target resolution preset.
  final ExportResolution resolution;

  /// Output frame rate.
  final int fps;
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
