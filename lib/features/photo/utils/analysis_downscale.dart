import 'dart:ui' as ui;

/// Returns a copy of [src] scaled so its longest side is at most [maxSide]
/// (or [src] itself when it's already small enough). Analysis helpers read
/// raw RGBA back from the GPU; on a 12MP photo that's ~48MB, so they run on
/// this instead. The caller must dispose the result when it's not [src].
Future<ui.Image> downscaleForAnalysis(ui.Image src, {int maxSide = 1024}) async {
  final longest = src.width > src.height ? src.width : src.height;
  if (longest <= maxSide) return src;

  final scale = maxSide / longest;
  final w = (src.width * scale).round().clamp(1, maxSide);
  final h = (src.height * scale).round().clamp(1, maxSide);

  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawImageRect(
    src,
    ui.Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.medium,
  );
  final picture = recorder.endRecording();
  final small = await picture.toImage(w, h);
  picture.dispose();
  return small;
}
