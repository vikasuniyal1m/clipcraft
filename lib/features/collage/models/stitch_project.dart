// Stitch collage session — photos joined end-to-end into a single strip,
// either stacked top-to-bottom or side-by-side, each kept at its natural
// aspect ratio and scaled to a common width (vertical) or height
// (horizontal).

enum StitchDirection { vertical, horizontal }

/// A single stitch collage editing session (export-and-discard).
class StitchProject {
  const StitchProject({
    required this.imagePaths,
    this.direction = StitchDirection.vertical,
    this.spacing = 0,
    this.backgroundColor = 0xFFFFFFFF,
  });

  factory StitchProject.empty() => const StitchProject(imagePaths: []);

  final List<String> imagePaths;
  final StitchDirection direction;

  /// Gap between images in output pixels.
  final double spacing;
  final int backgroundColor;

  bool get isEmpty => imagePaths.isEmpty;

  StitchProject _copyWith({
    List<String>? imagePaths,
    StitchDirection? direction,
    double? spacing,
    int? backgroundColor,
  }) {
    return StitchProject(
      imagePaths: imagePaths ?? this.imagePaths,
      direction: direction ?? this.direction,
      spacing: spacing ?? this.spacing,
      backgroundColor: backgroundColor ?? this.backgroundColor,
    );
  }

  StitchProject withAddedImages(List<String> paths) =>
      _copyWith(imagePaths: [...imagePaths, ...paths]);

  StitchProject withRemovedAt(int index) {
    final next = [...imagePaths]..removeAt(index);
    return _copyWith(imagePaths: next);
  }

  StitchProject withSwapped(int a, int b) {
    final next = [...imagePaths];
    final tmp = next[a];
    next[a] = next[b];
    next[b] = tmp;
    return _copyWith(imagePaths: next);
  }

  StitchProject withDirection(StitchDirection value) => _copyWith(direction: value);

  StitchProject withSpacing(double value) => _copyWith(spacing: value.clamp(0.0, 40.0));

  StitchProject withBackgroundColor(int argb) => _copyWith(backgroundColor: argb);
}
