import 'dart:ui' show Offset, Size;

import 'package:flutter_starter_kit/features/editor/widgets/editor_crop_panel.dart';
import 'package:flutter_starter_kit/features/export/utils/clip_crop_export_mapper.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_render_mapper.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('clip crop export', () {
    test('clipHasCropTransform detects zoom / aspect / rotation', () {
      const plain = VideoClip(
        id: 'c1',
        sourcePath: '/a.mp4',
        sourceDurationMs: 3000,
      );
      expect(clipHasCropTransform(plain), isFalse);

      expect(
        clipHasCropTransform(plain.copyWith(cropZoom: 20)),
        isTrue,
      );
      expect(
        clipHasCropTransform(
          plain.copyWith(cropAspectKey: CropAspectOption.ratio11.name),
        ),
        isTrue,
      );
      expect(
        clipHasCropTransform(plain.copyWith(rotation: 90)),
        isTrue,
      );
    });

    test('ffmpegClipCropFilterChain includes crop and transpose', () {
      final chain = ffmpegClipCropFilterChain(
        const ClipCropExportSpec(
          zoom: 1.2,
          offsetX: 0.2,
          offsetY: -0.1,
          aspectRatio: 1.0,
          rotationDegrees: 90,
        ),
      );
      expect(chain, contains('transpose=1'));
      expect(chain, contains('crop='));
    });

    test('mapClipCropToSegmentTransform returns cover transform', () {
      final transform = mapClipCropToSegmentTransform(
        clip: const VideoClip(
          id: 'c1',
          sourcePath: '/a.mp4',
          sourceDurationMs: 3000,
          cropZoom: 25,
          cropOffsetX: 0.3,
        ),
        outputWidth: 1080,
        outputHeight: 1920,
      );
      expect(transform.fit.name, 'cover');
      // zoom 1.225 -> source box is larger than the canvas (crop, not shrink).
      expect(transform.size!.width, greaterThan(1080));
      expect(transform.size!.height, greaterThan(1920));
    });

    test('mapClipCropToSegmentTransform pins plain clip to full canvas', () {
      final transform = mapClipCropToSegmentTransform(
        clip: const VideoClip(
          id: 'c1',
          sourcePath: '/a.mp4',
          sourceDurationMs: 3000,
        ),
        outputWidth: 1080,
        outputHeight: 1920,
      );
      expect(transform.fit.name, 'contain');
      expect(transform.offset, Offset.zero);
      expect(transform.size, const Size(1080, 1920));
    });
  });
}
