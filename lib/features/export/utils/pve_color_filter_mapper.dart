// Maps [PreviewLook] / per-clip grade → pro_video_editor [ColorFilter]s.

import 'package:pro_video_editor/pro_video_editor.dart' as pve;

import '../../editor/models/filter_catalog.dart';
import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/models/preview_look.dart';
import '../../projects/models/video_clip.dart';

/// Identity 4×5 color matrix (no grade).
const kIdentityColorMatrix = <double>[
  1, 0, 0, 0, 0,
  0, 1, 0, 0, 0,
  0, 0, 1, 0, 0,
  0, 0, 0, 1, 0,
];

/// True when [matrix] is effectively identity (no visible grade).
bool isIdentityColorMatrix(List<double> matrix, {double epsilon = 0.002}) {
  if (matrix.length != 20) return true;
  for (var i = 0; i < 20; i++) {
    if ((matrix[i] - kIdentityColorMatrix[i]).abs() > epsilon) {
      return false;
    }
  }
  return true;
}

/// Whether [look] applies any non-default color grade or matrix-based effect.
bool previewLookHasColorGrade(PreviewLook look) =>
    !isIdentityColorMatrix(exportColorMatrixForLook(look));

/// Full export matrix: filter sliders + matrix-based visual effects (sepia/vhs/glitch).
List<double> exportColorMatrixForLook(PreviewLook look) {
  var matrix = look.colorMatrix();
  final effect = _visualEffectColorMatrix(look.visualEffect);
  if (effect != null) {
    matrix = _multiplyColorMatrices(effect, matrix);
  }
  return matrix;
}

/// Matrix for one clip's [ClipFilterState] (no project visual effect).
List<double> exportColorMatrixForClipFilter(ClipFilterState filter) {
  final look = filter.toPreviewLook(
    filterPresetName: FilterCatalog.presetNameForId(filter.filterId),
  );
  return look.colorMatrix();
}

/// Builds timed PVE color filters: per-clip grades + optional project FX.
List<pve.ColorFilter> mapProjectColorFilters(EditorProject project) {
  final result = <pve.ColorFilter>[];

  for (final clip in project.videoClips) {
    final matrix = exportColorMatrixForClipFilter(clip.filter);
    if (isIdentityColorMatrix(matrix)) continue;
    final start = Duration(milliseconds: clip.timelineStartMs);
    final end = Duration(
      milliseconds: clip.timelineStartMs + clip.visibleDurationMs,
    );
    if (end <= start) continue;
    result.add(
      pve.ColorFilter(
        matrix: List<double>.from(matrix),
        startTime: start,
        endTime: end,
      ),
    );
  }

  final effect = _visualEffectColorMatrix(project.look.visualEffect);
  if (effect != null) {
    result.add(pve.ColorFilter(matrix: List<double>.from(effect)));
  }

  return result;
}

/// Builds PVE color filters for the whole export (null start/end = full duration).
List<pve.ColorFilter> mapPreviewLookToColorFilters(PreviewLook look) {
  final matrix = exportColorMatrixForLook(look);
  if (isIdentityColorMatrix(matrix)) {
    return const [];
  }
  return [
    pve.ColorFilter(matrix: List<double>.from(matrix)),
  ];
}

List<double>? _visualEffectColorMatrix(String? effectId) {
  return switch (effectId) {
    'glitch' || 'rgb' => const <double>[
      1.2, 0, 0.15, 0, 0,
      0, 1, 0, 0, 0,
      0.1, 0, 1.25, 0, 0,
      0, 0, 0, 1, 0,
    ],
    'sepia' || 'vhs' => const <double>[
      0.39, 0.77, 0.19, 0, 0,
      0.35, 0.69, 0.17, 0, 0,
      0.27, 0.53, 0.13, 0, 0,
      0, 0, 0, 1, 0,
    ],
    'flash' => const <double>[
      1.15, 0, 0, 0, 28,
      0, 1.15, 0, 0, 28,
      0, 0, 1.15, 0, 28,
      0, 0, 0, 1, 0,
    ],
    'light' || 'flare' => const <double>[
      1.12, 0.04, 0, 0, 12,
      0.02, 1.08, 0.02, 0, 10,
      0, 0.02, 0.95, 0, 4,
      0, 0, 0, 1, 0,
    ],
    'vivid' || 'pop' => const <double>[
      1.25, -0.1, -0.05, 0, 0,
      -0.05, 1.2, -0.05, 0, 0,
      -0.05, -0.1, 1.25, 0, 0,
      0, 0, 0, 1, 0,
    ],
    'noise' || 'grain' => const <double>[
      1.05, 0, 0, 0, 4,
      0, 1.02, 0, 0, 2,
      0, 0, 1.0, 0, 0,
      0, 0, 0, 1, 0,
    ],
    'zoom' => const <double>[
      1.05, 0, 0, 0, 0,
      0, 1.05, 0, 0, 0,
      0, 0, 1.05, 0, 0,
      0, 0, 0, 1, 0,
    ],
    'distortion' || 'warp' => const <double>[
      1.08, 0.05, -0.05, 0, 0,
      -0.03, 1.0, 0.05, 0, 0,
      0.04, -0.04, 1.06, 0, 0,
      0, 0, 0, 1, 0,
    ],
    _ => null,
  };
}

/// Affine 4×5 multiply: [outer] × [inner] (matches nested ColorFiltered order).
List<double> _multiplyColorMatrices(List<double> outer, List<double> inner) {
  final out = List<double>.filled(20, 0);
  for (var row = 0; row < 4; row++) {
    for (var col = 0; col < 5; col++) {
      var sum = 0.0;
      for (var k = 0; k < 4; k++) {
        sum += outer[row * 5 + k] * inner[k * 5 + col];
      }
      if (col == 4) sum += outer[row * 5 + 4];
      out[row * 5 + col] = sum;
    }
  }
  return out;
}

/// Exposes clip→matrix for unit tests.
List<double> exportColorMatrixForClipForTest(VideoClip clip) =>
    exportColorMatrixForClipFilter(clip.filter);
