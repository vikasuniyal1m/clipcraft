// AI Blend session — two photos merged into one frame with a feathered
// gradient transition between them (no real ML; a fast, offline
// approximation of the "seamless blend" look).

enum BlendDirection { horizontal, vertical }

/// A single AI Blend editing session (export-and-discard).
class AiBlendProject {
  const AiBlendProject({
    required this.imagePaths,
    this.direction = BlendDirection.horizontal,
    this.feather = 0.3,
  });

  factory AiBlendProject.empty() => const AiBlendProject(imagePaths: [null, null]);

  /// Exactly two slots: [0] is the base photo, [1] blends on top of it.
  final List<String?> imagePaths;
  final BlendDirection direction;

  /// Width of the transition zone as a fraction (0..1) of the canvas's
  /// main-axis extent, centered at the midpoint.
  final double feather;

  bool get isComplete => imagePaths[0] != null && imagePaths[1] != null;

  AiBlendProject _copyWith({
    List<String?>? imagePaths,
    BlendDirection? direction,
    double? feather,
  }) {
    return AiBlendProject(
      imagePaths: imagePaths ?? this.imagePaths,
      direction: direction ?? this.direction,
      feather: feather ?? this.feather,
    );
  }

  AiBlendProject withImageAt(int index, String path) {
    final next = [...imagePaths];
    next[index] = path;
    return _copyWith(imagePaths: next);
  }

  AiBlendProject withDirection(BlendDirection value) => _copyWith(direction: value);

  AiBlendProject withFeather(double value) => _copyWith(feather: value.clamp(0.05, 1.0));
}
