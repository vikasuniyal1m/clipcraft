// Bakes baked pose / motion-track samples into FFmpeg x/y expressions so
// export matches preview (layer follows hand/body/face on the real video).

import '../../projects/models/motion_track_point.dart';

/// One clip-local sample used to build piecewise FFmpeg exprs.
class MotionTrackExportSample {
  const MotionTrackExportSample({
    required this.clipLocalSec,
    required this.xPercent,
    required this.yPercent,
  });

  final double clipLocalSec;
  final double xPercent;
  final double yPercent;
}

/// Resolves [points] the same way preview does (offset from first sample).
List<MotionTrackExportSample> motionTrackExportSamples({
  required List<MotionTrackPoint> points,
  required double baseX,
  required double baseY,
  required int clipTimelineStartMs,
}) {
  if (points.isEmpty) return const [];
  final sorted = [...points]..sort((a, b) => a.timeMs.compareTo(b.timeMs));
  final first = sorted.first;
  return [
    for (final p in sorted)
      MotionTrackExportSample(
        clipLocalSec: ((p.timeMs - clipTimelineStartMs) / 1000.0),
        xPercent: (((baseX + (p.x - first.x)).clamp(-1.0, 1.0) + 1) / 2) * 100,
        yPercent: (((baseY + (p.y - first.y)).clamp(-1.0, 1.0) + 1) / 2) * 100,
      ),
  ];
}

/// Piecewise-linear FFmpeg expression over `t` (clip-local seconds).
///
/// Commas are escaped (`\,`) for filtergraph safety.
String buildPiecewiseLinearExpr({
  required List<double> timesSec,
  required List<double> values,
}) {
  assert(timesSec.length == values.length);
  if (timesSec.isEmpty) return '50';
  if (timesSec.length == 1) {
    return values.first.toStringAsFixed(2);
  }

  String leaf(int i) {
    if (i >= timesSec.length - 1) {
      return values.last.toStringAsFixed(2);
    }
    final t0 = timesSec[i].toStringAsFixed(3);
    final t1 = timesSec[i + 1].toStringAsFixed(3);
    final v0 = values[i].toStringAsFixed(2);
    final v1 = values[i + 1].toStringAsFixed(2);
    final span = (timesSec[i + 1] - timesSec[i]).abs() < 0.001
        ? '0.001'
        : (timesSec[i + 1] - timesSec[i]).toStringAsFixed(3);
    final lerp =
        '$v0+($v1-$v0)*(t-$t0)/$span';
    return 'if(lt(t\\,$t1)\\,$lerp\\,${leaf(i + 1)})';
  }

  final t0 = timesSec.first.toStringAsFixed(3);
  final v0 = values.first.toStringAsFixed(2);
  return 'if(lt(t\\,$t0)\\,$v0\\,${leaf(0)})';
}

/// Drawtext `x=` / `y=` when a pose path is present (percent of frame).
({String x, String y})? buildMotionTrackedDrawtextXy({
  required List<MotionTrackPoint> points,
  required double baseX,
  required double baseY,
  required int clipTimelineStartMs,
}) {
  final samples = motionTrackExportSamples(
    points: points,
    baseX: baseX,
    baseY: baseY,
    clipTimelineStartMs: clipTimelineStartMs,
  );
  if (samples.isEmpty) return null;
  final times = [for (final s in samples) s.clipLocalSec];
  final xs = [for (final s in samples) s.xPercent];
  final ys = [for (final s in samples) s.yPercent];
  final xExpr = buildPiecewiseLinearExpr(timesSec: times, values: xs);
  final yExpr = buildPiecewiseLinearExpr(timesSec: times, values: ys);
  return (
    x: "'(main_w-text_w)*($xExpr)/100'",
    y: "'(main_h-text_h)*($yExpr)/100'",
  );
}

/// Overlay `x=` / `y=` for image/GIF stickers (pixel, using `W`/`H`/`w`/`h`).
({String x, String y})? buildMotionTrackedOverlayXy({
  required List<MotionTrackPoint> points,
  required double baseX,
  required double baseY,
  required int outputWidth,
  required int outputHeight,
  required double overlayWidth,
  required double overlayHeight,
  int clipTimelineStartMs = 0,
}) {
  final samples = motionTrackExportSamples(
    points: points,
    baseX: baseX,
    baseY: baseY,
    clipTimelineStartMs: clipTimelineStartMs,
  );
  if (samples.isEmpty) return null;
  final times = [for (final s in samples) s.clipLocalSec];
  // Convert percent → top-left pixel for a centered overlay box.
  final xs = [
    for (final s in samples)
      (s.xPercent / 100.0) * outputWidth - overlayWidth / 2,
  ];
  final ys = [
    for (final s in samples)
      (s.yPercent / 100.0) * outputHeight - overlayHeight / 2,
  ];
  return (
    x: "'${buildPiecewiseLinearExpr(timesSec: times, values: xs)}'",
    y: "'${buildPiecewiseLinearExpr(timesSec: times, values: ys)}'",
  );
}
