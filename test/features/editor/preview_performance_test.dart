import 'dart:io';

import 'package:flutter_starter_kit/features/projects/models/clip_keyframe.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('VideoClip caches playsReversedBake file validity and supports invalidation',
      () async {
    final dir = await Directory.systemTemp.createTemp('clip_cache_test_');
    addTearDown(() async {
      if (dir.existsSync()) await dir.delete(recursive: true);
    });

    final bakeFile = File(p.join(dir.path, 'rev.mp4'));
    await bakeFile.writeAsBytes(List<int>.filled(2048, 1));
    VideoClip.invalidateCachePath(bakeFile.path);

    final clip = VideoClip(
      id: 'c1',
      sourcePath: '/orig.mp4',
      sourceDurationMs: 4000,
      reversed: true,
      reversedCachePath: bakeFile.path,
    );

    expect(clip.playsReversedBake, isTrue);

    // Deleting the file on disk keeps returning the cached validity until
    // explicitly invalidated, proving no per-tick disk I/O occurs.
    await bakeFile.delete();
    expect(clip.playsReversedBake, isTrue);

    VideoClip.invalidateCachePath(bakeFile.path);
    expect(clip.playsReversedBake, isFalse);

    VideoClip.registerValidCachePath(bakeFile.path);
    expect(clip.playsReversedBake, isTrue);
    VideoClip.invalidateCachePath(bakeFile.path);
  });

  test('VideoClip.transformAt interpolates full keyframe transform fields', () {
    const clip = VideoClip(
      id: 'c2',
      sourcePath: '/orig.mp4',
      sourceDurationMs: 4000,
      keyframes: [
        ClipTransformKeyframe(
          timeMs: 0,
          x: -0.5,
          y: 0.0,
          scale: 1.0,
          rotationDeg: 0,
          opacity: 0.2,
        ),
        ClipTransformKeyframe(
          timeMs: 1000,
          x: 0.5,
          y: 0.4,
          scale: 2.0,
          rotationDeg: 90,
          opacity: 1.0,
        ),
      ],
    );

    final mid = clip.transformAt(500);
    expect(mid.x, closeTo(0.0, 1e-6));
    expect(mid.y, closeTo(0.2, 1e-6));
    expect(mid.scale, closeTo(1.5, 1e-6));
    expect(mid.rotationDeg, closeTo(45.0, 1e-6));
    expect(mid.opacity, closeTo(0.6, 1e-6));
  });
}
