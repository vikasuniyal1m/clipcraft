// Stitch collage session — photos joined end-to-end into a single strip,
// either stacked top-to-bottom or side-by-side, each kept at its natural
// aspect ratio and scaled to a common width (vertical) or height
// (horizontal).

import 'collage_project.dart' show CollageCellTransform;

enum StitchDirection { vertical, horizontal }

/// How the canvas area behind/around the stitched strip (the margin and
/// inter-item spacing) is filled.
enum StitchBackgroundMode { solid, gradient, blur }

/// A single stitch collage editing session (export-and-discard).
class StitchProject {
  const StitchProject({
    required this.imagePaths,
    this.direction = StitchDirection.vertical,
    this.spacing = 0,
    this.outerMargin = 12,
    this.backgroundColor = 0xFFFFFFFF,
    this.backgroundMode = StitchBackgroundMode.solid,
    this.gradientColors = const [0xFFFFFFFF, 0xFFD6D6D6],
    this.transforms = const [],
    this.filterIds = const [],
  });

  factory StitchProject.empty() => const StitchProject(imagePaths: []);

  final List<String> imagePaths;
  final StitchDirection direction;

  /// Gap between images in output pixels.
  final double spacing;

  /// Gap between the strip and the canvas edge — independent of [spacing]
  /// so the two can be sized separately, same split as the grid collage's
  /// own spacing/outerSpacing pair.
  final double outerMargin;
  final int backgroundColor;
  final StitchBackgroundMode backgroundMode;

  /// Used when [backgroundMode] is [StitchBackgroundMode.gradient] — top-
  /// left to bottom-right, exactly two stops.
  final List<int> gradientColors;

  /// Per-item pan/zoom/rotate/flip, parallel to [imagePaths] — same
  /// [CollageCellTransform] the grid collage uses per cell, reused as-is
  /// so "crop" behaves identically everywhere in the app.
  final List<CollageCellTransform> transforms;

  /// Per-item filter preset id (see FilterCatalog), parallel to
  /// [imagePaths]; null means no filter.
  final List<String?> filterIds;

  bool get isEmpty => imagePaths.isEmpty;

  StitchProject _copyWith({
    List<String>? imagePaths,
    StitchDirection? direction,
    double? spacing,
    double? outerMargin,
    int? backgroundColor,
    StitchBackgroundMode? backgroundMode,
    List<int>? gradientColors,
    List<CollageCellTransform>? transforms,
    List<String?>? filterIds,
  }) {
    return StitchProject(
      imagePaths: imagePaths ?? this.imagePaths,
      direction: direction ?? this.direction,
      spacing: spacing ?? this.spacing,
      outerMargin: outerMargin ?? this.outerMargin,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      backgroundMode: backgroundMode ?? this.backgroundMode,
      gradientColors: gradientColors ?? this.gradientColors,
      transforms: transforms ?? this.transforms,
      filterIds: filterIds ?? this.filterIds,
    );
  }

  StitchProject withAddedImages(List<String> paths) => _copyWith(
    imagePaths: [...imagePaths, ...paths],
    transforms: [
      ...transforms,
      ...List.filled(paths.length, CollageCellTransform.identity),
    ],
    filterIds: [...filterIds, ...List<String?>.filled(paths.length, null)],
  );

  StitchProject withRemovedAt(int index) {
    final next = [...imagePaths]..removeAt(index);
    final nextTransforms = [...transforms]..removeAt(index);
    final nextFilters = [...filterIds]..removeAt(index);
    return _copyWith(
      imagePaths: next,
      transforms: nextTransforms,
      filterIds: nextFilters,
    );
  }

  StitchProject withSwapped(int a, int b) {
    final next = [...imagePaths];
    final tmp = next[a];
    next[a] = next[b];
    next[b] = tmp;
    final nextTransforms = [...transforms];
    final tmpT = nextTransforms[a];
    nextTransforms[a] = nextTransforms[b];
    nextTransforms[b] = tmpT;
    final nextFilters = [...filterIds];
    final tmpF = nextFilters[a];
    nextFilters[a] = nextFilters[b];
    nextFilters[b] = tmpF;
    return _copyWith(
      imagePaths: next,
      transforms: nextTransforms,
      filterIds: nextFilters,
    );
  }

  /// Applies a full reordering — [newOrder] is a permutation of
  /// `0..imagePaths.length-1`, e.g. from the drag-and-drop reorder tray.
  StitchProject withReordered(List<int> newOrder) {
    return _copyWith(
      imagePaths: [for (final i in newOrder) imagePaths[i]],
      transforms: [for (final i in newOrder) transforms[i]],
      filterIds: [for (final i in newOrder) filterIds[i]],
    );
  }

  StitchProject withReplacedAt(int index, String path) {
    final next = [...imagePaths];
    next[index] = path;
    return _copyWith(imagePaths: next);
  }

  StitchProject withTransformAt(int index, CollageCellTransform transform) {
    final next = [...transforms];
    next[index] = transform;
    return _copyWith(transforms: next);
  }

  StitchProject withFilterAt(int index, String? filterId) {
    final next = [...filterIds];
    next[index] = filterId;
    return _copyWith(filterIds: next);
  }

  StitchProject withDirection(StitchDirection value) =>
      _copyWith(direction: value);

  StitchProject withSpacing(double value) =>
      _copyWith(spacing: value.clamp(0.0, 40.0));

  StitchProject withOuterMargin(double value) =>
      _copyWith(outerMargin: value.clamp(0.0, 60.0));

  StitchProject withBackgroundColor(int argb) =>
      _copyWith(backgroundColor: argb, backgroundMode: StitchBackgroundMode.solid);

  StitchProject withBackgroundMode(StitchBackgroundMode mode) =>
      _copyWith(backgroundMode: mode);

  StitchProject withGradientColors(int start, int end) =>
      _copyWith(gradientColors: [start, end], backgroundMode: StitchBackgroundMode.gradient);
}
