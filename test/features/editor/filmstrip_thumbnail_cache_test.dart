import 'dart:typed_data';

import 'package:flutter_starter_kit/features/editor/utils/filmstrip_thumbnail_cache.dart';
import 'package:flutter_starter_kit/features/editor/utils/timeline_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('computeFilmstripSampleTimesMs spaces samples across trim range', () {
    final times = computeFilmstripSampleTimesMs(
      trimStartMs: 1000,
      trimEndMs: 5000,
      frameCount: 4,
      bucketMs: 250,
    );
    expect(times, hasLength(4));
    expect(times.first, greaterThanOrEqualTo(1000));
    expect(times.last, lessThanOrEqualTo(5000));
    // Distinct, strictly increasing timestamps across the clip duration.
    for (var i = 1; i < times.length; i++) {
      expect(times[i], greaterThan(times[i - 1]));
    }
  });

  test('FilmstripThumbnailCache enforces LRU bound and concurrency limit',
      () async {
    var active = 0;
    var peakActive = 0;
    final cache = FilmstripThumbnailCache(
      maxEntries: 2,
      maxConcurrent: 2,
      loader: ({required videoPath, required timeMs}) async {
        active++;
        if (active > peakActive) peakActive = active;
        await Future<void>.delayed(const Duration(milliseconds: 10));
        active--;
        return Uint8List.fromList([timeMs & 0xFF]);
      },
    );

    final results = await Future.wait([
      cache.request('/v.mp4', 0),
      cache.request('/v.mp4', 500),
      cache.request('/v.mp4', 1000),
      cache.request('/v.mp4', 1500),
    ]);

    expect(results.every((b) => b != null), isTrue);
    expect(peakActive, lessThanOrEqualTo(2));
    expect(cache.length, 2);
  });

  test('timeline zoom helpers clamp range and preserve 56 px/s default', () {
    expect(kTimelinePixelsPerSecond, 56);
    expect(timelinePixelsPerSecondForZoom(1.0), 56);
    expect(
      timelinePixelsPerSecondForZoom(0.1),
      56 * kTimelineMinZoom,
    );
    expect(
      timelinePixelsPerSecondForZoom(10.0),
      56 * kTimelineMaxZoom,
    );
    final zoomedPps = timelinePixelsPerSecondForZoom(2.0);
    expect(timelineWidthForMs(1000, pixelsPerSecond: zoomedPps), 112);
    expect(timelineMsForPixelDelta(112, pixelsPerSecond: zoomedPps), 1000);
  });
}
