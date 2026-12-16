// FFmpeg helpers for animated GIF / image sticker overlays.

import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../../projects/models/sticker_layer.dart';
import 'motion_track_export.dart';
import 'pve_render_mapper.dart';

/// True when [layer] needs a file/network overlay (not emoji drawtext).
bool stickerNeedsMediaOverlay(StickerLayer layer) {
  if (layer.isEmoji) return false;
  final path = layer.sourcePath?.trim();
  if (path == null || path.isEmpty) return false;
  return layer.visibleDurationMs > 0;
}

/// Media stickers that should be composited in the FFmpeg overlay pass.
List<StickerLayer> mediaOverlayStickers(List<StickerLayer> layers) {
  return layers.where(stickerNeedsMediaOverlay).toList(growable: false);
}

/// Resolves [sourcePath] to a local file (downloads http(s) into [workDir]).
Future<String?> resolveStickerMediaPath({
  required String sourcePath,
  required Directory workDir,
  Dio? dio,
}) async {
  final path = sourcePath.trim();
  if (path.isEmpty) return null;
  final lower = path.toLowerCase();
  if (lower.startsWith('http://') || lower.startsWith('https://')) {
    final ext = _guessExt(lower);
    final fileName =
        'sticker_${path.hashCode.abs().toRadixString(16)}$ext';
    final out = File(p.join(workDir.path, fileName));
    if (out.existsSync() && out.lengthSync() > 0) return out.path;
    try {
      final client = dio ?? Dio();
      await client.download(path, out.path);
      if (out.existsSync() && out.lengthSync() > 0) return out.path;
    } catch (_) {
      return null;
    }
    return null;
  }
  if (File(path).existsSync()) return path;
  return null;
}

String _guessExt(String lowerUrl) {
  if (lowerUrl.contains('.gif')) return '.gif';
  if (lowerUrl.contains('.webp')) return '.webp';
  if (lowerUrl.contains('.png')) return '.png';
  if (lowerUrl.contains('.jpg') || lowerUrl.contains('.jpeg')) return '.jpg';
  return '.bin';
}

/// One resolved overlay input for FFmpeg.
class StickerOverlayInput {
  const StickerOverlayInput({
    required this.layer,
    required this.localPath,
  });

  final StickerLayer layer;
  final String localPath;
}

/// Filter graph for media sticker overlays on input `0:v`.
///
/// [inputs] are additional inputs starting at index 1.
({String filterComplex, String outputLabel})? buildStickerOverlayFilterComplex({
  required List<StickerOverlayInput> inputs,
  required int outputWidth,
  required int outputHeight,
  int fps = 30,
  String baseLabel = '0:v',
}) {
  if (inputs.isEmpty) return null;

  final safeFps = fps <= 0 ? 30 : fps;
  final filterParts = <String>[];
  var lastLabel = baseLabel;

  for (var i = 0; i < inputs.length; i++) {
    final layer = inputs[i].layer;
    final inputIndex = i + 1;
    final layout = stickerExportLayout(
      layer: layer,
      outputWidth: outputWidth,
      outputHeight: outputHeight,
    );
    final w = layout.size.width.round().clamp(8, outputWidth);
    final h = layout.size.height.round().clamp(8, outputHeight);
    final trackedXy = layer.motionTrackPoints.isEmpty
        ? null
        : buildMotionTrackedOverlayXy(
            points: layer.motionTrackPoints,
            baseX: layer.x,
            baseY: layer.y,
            outputWidth: outputWidth,
            outputHeight: outputHeight,
            overlayWidth: w.toDouble(),
            overlayHeight: h.toDouble(),
          );
    final x = trackedXy?.x ?? '${layout.offset.dx.round()}';
    final y = trackedXy?.y ?? '${layout.offset.dy.round()}';
    final startSec = layer.timelineStartMs / 1000.0;
    final endSec = layer.timelineEndMs / 1000.0;
    final opacity = layer.opacity.clamp(0.0, 1.0);
    final rotDeg = layer.rotation;
    final prep = 'stprep$i';
    final outLabel = i == inputs.length - 1 ? 'vout' : 'vst$i';

    final chain = StringBuffer(
      '[$inputIndex:v]fps=$safeFps,scale=$w:$h:force_original_aspect_ratio=decrease,'
      'format=rgba',
    );
    if (rotDeg != 0) {
      final rad = rotDeg * math.pi / 180;
      chain.write(',rotate=$rad:ow=rotw(iw):oh=roth(ih):c=none');
    }
    if (opacity < 0.999) {
      chain.write(
        ',colorchannelmixer=aa=${opacity.toStringAsFixed(3)}',
      );
    }
    // Align GIF/image timeline so frame 0 starts when the sticker appears.
    chain.write(
      ',setpts=PTS-STARTPTS+${startSec.toStringAsFixed(3)}/TB[$prep]',
    );
    filterParts.add(chain.toString());

    filterParts.add(
      '[$lastLabel][$prep]overlay=$x:$y:'
      "enable='between(t,${startSec.toStringAsFixed(3)},${endSec.toStringAsFixed(3)})'"
      '[$outLabel]',
    );
    lastLabel = outLabel;
  }

  return (
    filterComplex: filterParts.join(';'),
    outputLabel: lastLabel,
  );
}
