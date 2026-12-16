// Minimal .cube LUT parser → 3D table sample for preview bake.

import 'dart:io';
import 'dart:math' as math;

/// Parsed 3D LUT from a `.cube` file.
class LutCube {
  LutCube({
    required this.size,
    required this.data,
    this.title = '',
  });

  final int size;
  final List<double> data; // RGB triplets, length = size^3 * 3
  final String title;

  /// Loads a .cube text file from [path].
  static Future<LutCube> loadFile(String path) async {
    final text = await File(path).readAsString();
    return parse(text);
  }

  /// Parses Adobe/Resolve-style `.cube` text.
  static LutCube parse(String text) {
    var size = 0;
    final values = <double>[];
    var title = '';
    for (final raw in text.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('TITLE')) {
        title = line.replaceFirst(RegExp(r'^TITLE\s+"?'), '').replaceAll('"', '');
        continue;
      }
      if (line.startsWith('LUT_3D_SIZE')) {
        size = int.tryParse(line.split(RegExp(r'\s+')).last) ?? 0;
        continue;
      }
      if (line.startsWith('DOMAIN_') ||
          line.startsWith('LUT_1D') ||
          line.startsWith('LUT_3D_INPUT')) {
        continue;
      }
      final parts = line.split(RegExp(r'\s+'));
      if (parts.length >= 3) {
        final r = double.tryParse(parts[0]);
        final g = double.tryParse(parts[1]);
        final b = double.tryParse(parts[2]);
        if (r != null && g != null && b != null) {
          values.addAll([r, g, b]);
        }
      }
    }
    if (size <= 1) {
      final n = values.length ~/ 3;
      size = math.pow(n, 1 / 3).round();
    }
    final expected = size * size * size * 3;
    if (size < 2 || values.length < expected) {
      throw StateError('Invalid .cube LUT (size=$size, values=${values.length}).');
    }
    return LutCube(
      size: size,
      data: values.sublist(0, expected),
      title: title,
    );
  }

  /// Samples RGB in 0..1 → mapped RGB 0..1 (trilinear).
  (double, double, double) map(double r, double g, double b) {
    final maxI = size - 1;
    final rr = r.clamp(0.0, 1.0) * maxI;
    final gg = g.clamp(0.0, 1.0) * maxI;
    final bb = b.clamp(0.0, 1.0) * maxI;
    final r0 = rr.floor();
    final g0 = gg.floor();
    final b0 = bb.floor();
    final r1 = math.min(r0 + 1, maxI);
    final g1 = math.min(g0 + 1, maxI);
    final b1 = math.min(b0 + 1, maxI);
    final fr = rr - r0;
    final fg = gg - g0;
    final fb = bb - b0;

    (double, double, double) at(int ri, int gi, int bi) {
      final i = ((bi * size + gi) * size + ri) * 3;
      return (data[i], data[i + 1], data[i + 2]);
    }

    (double, double, double) lerp3(
      (double, double, double) a,
      (double, double, double) b,
      double t,
    ) =>
        (
          a.$1 + (b.$1 - a.$1) * t,
          a.$2 + (b.$2 - a.$2) * t,
          a.$3 + (b.$3 - a.$3) * t,
        );

    final c000 = at(r0, g0, b0);
    final c100 = at(r1, g0, b0);
    final c010 = at(r0, g1, b0);
    final c110 = at(r1, g1, b0);
    final c001 = at(r0, g0, b1);
    final c101 = at(r1, g0, b1);
    final c011 = at(r0, g1, b1);
    final c111 = at(r1, g1, b1);

    final c00 = lerp3(c000, c100, fr);
    final c10 = lerp3(c010, c110, fr);
    final c01 = lerp3(c001, c101, fr);
    final c11 = lerp3(c011, c111, fr);
    final c0 = lerp3(c00, c10, fg);
    final c1 = lerp3(c01, c11, fg);
    return lerp3(c0, c1, fb);
  }

  /// Approximate 5×4 ColorFilter matrix for live preview (export still uses lut3d).
  ///
  /// Fits a linear map through black / primaries / white samples of this LUT.
  List<double> approximateColorMatrix() {
    final black = map(0, 0, 0);
    final red = map(1, 0, 0);
    final green = map(0, 1, 0);
    final blue = map(0, 0, 1);
    // Column-major-ish Flutter ColorFilter.matrix layout:
    // [ R.r R.g R.b R.a R.off
    //   G.r G.g G.b G.a G.off
    //   B.r B.g B.b B.a B.off
    //   A.r A.g A.b A.a A.off ]
    return <double>[
      red.$1 - black.$1, green.$1 - black.$1, blue.$1 - black.$1, 0, black.$1,
      red.$2 - black.$2, green.$2 - black.$2, blue.$2 - black.$2, 0, black.$2,
      red.$3 - black.$3, green.$3 - black.$3, blue.$3 - black.$3, 0, black.$3,
      0, 0, 0, 1, 0,
    ];
  }
}

/// Caches approx matrices so preview does not re-parse .cube every frame.
abstract final class LutPreviewCache {
  static final Map<String, List<double>> _matrixByPath = {};

  static Future<List<double>?> matrixForPath(String? path) async {
    final p = path?.trim();
    if (p == null || p.isEmpty) return null;
    final hit = _matrixByPath[p];
    if (hit != null) return hit;
    try {
      final cube = await LutCube.loadFile(p);
      final matrix = cube.approximateColorMatrix();
      _matrixByPath[p] = matrix;
      return matrix;
    } catch (_) {
      return null;
    }
  }

  static void invalidate(String? path) {
    final p = path?.trim();
    if (p != null) _matrixByPath.remove(p);
  }
}
