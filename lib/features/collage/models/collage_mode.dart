// The four collage styles offered from the entry sheet — same shape as
// InShot's Collage chooser (Grid / Freestyle / AI Blend / Stitch).

enum CollageMode { grid, freestyle, stitch, aiBlend }

extension CollageModeLabel on CollageMode {
  String get label {
    switch (this) {
      case CollageMode.grid:
        return 'Grid';
      case CollageMode.freestyle:
        return 'Freestyle';
      case CollageMode.stitch:
        return 'Stitch';
      case CollageMode.aiBlend:
        return 'AI Blend';
    }
  }
}
