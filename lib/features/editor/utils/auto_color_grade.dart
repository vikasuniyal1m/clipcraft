// One-tap Auto Color Grade for video clips → [ClipFilterState].

import 'dart:io';
import 'dart:ui' as ui;

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path_provider/path_provider.dart';

import '../../photo/utils/auto_enhance.dart';
import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/video_clip.dart';

/// Named one-tap looks (no frame sample needed).
enum AutoColorGradePreset {
  auto,
  cinematic,
  vibrant,
  soft,
  cool,
  warm,
}

extension AutoColorGradePresetX on AutoColorGradePreset {
  String get label => switch (this) {
        AutoColorGradePreset.auto => 'Auto',
        AutoColorGradePreset.cinematic => 'Cinematic',
        AutoColorGradePreset.vibrant => 'Vibrant',
        AutoColorGradePreset.soft => 'Soft',
        AutoColorGradePreset.cool => 'Cool',
        AutoColorGradePreset.warm => 'Warm',
      };

  /// Fixed grade when not [AutoColorGradePreset.auto].
  ClipFilterState? get fixedGrade => switch (this) {
        AutoColorGradePreset.auto => null,
        AutoColorGradePreset.cinematic => const ClipFilterState(
            contrast: 0.18,
            saturation: -0.12,
            temperature: 0.08,
            fade: 0.12,
            vignette: 0.22,
            shadows: 0.1,
          ),
        AutoColorGradePreset.vibrant => const ClipFilterState(
            contrast: 0.12,
            saturation: 0.28,
            exposure: 0.05,
          ),
        AutoColorGradePreset.soft => const ClipFilterState(
            contrast: -0.08,
            saturation: -0.05,
            fade: 0.18,
            highlights: -0.1,
            sharpen: -0.05,
          ),
        AutoColorGradePreset.cool => const ClipFilterState(
            temperature: -0.28,
            tint: 0.06,
            saturation: 0.05,
            contrast: 0.06,
          ),
        AutoColorGradePreset.warm => const ClipFilterState(
            temperature: 0.32,
            tint: -0.04,
            saturation: 0.08,
            exposure: 0.04,
          ),
      };
}

/// Maps photo [AutoEnhanceAdjustments] into a video [ClipFilterState].
ClipFilterState clipFilterFromAutoEnhance(
  AutoEnhanceAdjustments adj, {
  ClipFilterState base = const ClipFilterState(),
}) {
  return base.copyWith(
    brightness: adj.brightness,
    contrast: adj.contrast,
    saturation: adj.saturation,
    exposure: (adj.brightness * 0.35).clamp(-0.25, 0.25),
  );
}

/// Samples a mid-frame from [clip] and returns an auto grade, or [fallback].
Future<ClipFilterState> computeVideoAutoColorGrade({
  required VideoClip clip,
  ClipFilterState base = const ClipFilterState(),
  ClipFilterState fallback = const ClipFilterState(
    brightness: 0.06,
    contrast: 0.1,
    saturation: 0.08,
  ),
}) async {
  final input = clip.sourcePath.trim();
  if (input.isEmpty || !File(input).existsSync()) return fallback;

  final sampleAtMs = clip.trimStartMs +
      ((clip.effectiveTrimEndMs - clip.trimStartMs) / 2).round();
  final dir = await getTemporaryDirectory();
  final framePath =
      '${dir.path}/clipkit_autograde_${DateTime.now().millisecondsSinceEpoch}.jpg';

  try {
    final command =
        '-y -ss ${(sampleAtMs / 1000).toStringAsFixed(3)} -i "$input" '
        '-vframes 1 -q:v 3 "$framePath"';
    final session = await FFmpegKit.execute(command);
    final code = await session.getReturnCode();
    if (!ReturnCode.isSuccess(code) || !File(framePath).existsSync()) {
      return fallback;
    }
    final bytes = await File(framePath).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final adj = await computeAutoEnhance(image);
    image.dispose();
    if (adj.isNoOp) return fallback;
    return clipFilterFromAutoEnhance(adj, base: base);
  } catch (_) {
    return fallback;
  } finally {
    try {
      final f = File(framePath);
      if (f.existsSync()) await f.delete();
    } catch (_) {}
  }
}

/// Resolves [preset] for [clip] (samples frame when Auto).
Future<ClipFilterState> resolveAutoColorGrade({
  required VideoClip clip,
  required AutoColorGradePreset preset,
}) async {
  final fixed = preset.fixedGrade;
  if (fixed != null) {
    // Keep filter id/intensity from current clip; replace adjustments.
    return fixed.copyWith(
      filterId: clip.filter.filterId,
      intensity: clip.filter.intensity,
      lutPath: clip.filter.lutPath,
      curvePoints: clip.filter.curvePoints,
      hslBands: clip.filter.hslBands,
    );
  }
  return computeVideoAutoColorGrade(clip: clip, base: clip.filter);
}
