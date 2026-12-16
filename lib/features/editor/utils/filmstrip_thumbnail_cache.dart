// Progressive, bounded LRU cache for time-spaced timeline filmstrip frames.

import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:get_thumbnail_video/index.dart';
import 'package:get_thumbnail_video/video_thumbnail.dart';

/// Signature for extracting a single JPEG frame at [timeMs] from [videoPath].
typedef FilmstripFrameLoader = Future<Uint8List?> Function({
  required String videoPath,
  required int timeMs,
});

/// Computes evenly spaced sample timestamps across `[trimStartMs, trimEndMs]`
/// quantized to [bucketMs] so small zoom changes reuse cached frames.
List<int> computeFilmstripSampleTimesMs({
  required int trimStartMs,
  required int trimEndMs,
  required int frameCount,
  int bucketMs = 250,
}) {
  if (frameCount <= 0) return const [];
  final start = trimStartMs < 0 ? 0 : trimStartMs;
  final end = trimEndMs > start ? trimEndMs : start;
  if (frameCount == 1 || end <= start) {
    return [_quantizeMs(start, bucketMs)];
  }
  final span = end - start;
  return List<int>.generate(frameCount, (index) {
    final fraction = (index + 0.5) / frameCount;
    final raw = start + (span * fraction).round();
    return _quantizeMs(raw.clamp(start, end), bucketMs);
  }, growable: false);
}

int _quantizeMs(int ms, int bucketMs) {
  if (bucketMs <= 1) return ms;
  return ((ms + bucketMs ~/ 2) ~/ bucketMs) * bucketMs;
}

/// Bounded in-memory LRU cache + concurrency-limited loader for filmstrip stills.
///
/// Prevents UI-thread stalls and platform-channel floods when scrubbing or
/// pinching to zoom on long timelines.
class FilmstripThumbnailCache {
  FilmstripThumbnailCache({
    this.maxEntries = 120,
    this.maxConcurrent = 2,
    FilmstripFrameLoader? loader,
  }) : _loader = loader ?? _defaultLoader;

  /// Shared singleton used by the editor timeline filmstrip.
  static final FilmstripThumbnailCache instance = FilmstripThumbnailCache();

  final int maxEntries;
  final int maxConcurrent;
  final FilmstripFrameLoader _loader;

  final LinkedHashMap<String, Uint8List> _cache =
      LinkedHashMap<String, Uint8List>();
  final Map<String, Future<Uint8List?>> _inFlight = {};
  final Queue<_PendingFrameJob> _queue = Queue<_PendingFrameJob>();
  int _activeLoads = 0;

  static Future<Uint8List?> _defaultLoader({
    required String videoPath,
    required int timeMs,
  }) async {
    try {
      return await VideoThumbnail.thumbnailData(
        video: videoPath,
        imageFormat: ImageFormat.JPEG,
        maxWidth: 128,
        quality: 55,
        timeMs: timeMs,
      );
    } catch (_) {
      return null;
    }
  }

  static String _key(String videoPath, int timeMs) => '$videoPath|$timeMs';

  /// Synchronous cache lookup (touches LRU order on hit).
  Uint8List? getCached(String videoPath, int timeMs) {
    final key = _key(videoPath, timeMs);
    final bytes = _cache.remove(key);
    if (bytes != null) {
      _cache[key] = bytes;
    }
    return bytes;
  }

  /// Requests the frame for [videoPath] at [timeMs], queuing behind at most
  /// [maxConcurrent] active extractions.
  Future<Uint8List?> request(String videoPath, int timeMs) {
    final key = _key(videoPath, timeMs);
    final hit = getCached(videoPath, timeMs);
    if (hit != null) return SynchronousFuture<Uint8List?>(hit);

    final existing = _inFlight[key];
    if (existing != null) return existing;

    final completer = Completer<Uint8List?>();
    final future = completer.future;
    _inFlight[key] = future;

    _queue.add(_PendingFrameJob(
      key: key,
      videoPath: videoPath,
      timeMs: timeMs,
      completer: completer,
    ));
    _pumpQueue();
    return future;
  }

  void _pumpQueue() {
    while (_activeLoads < maxConcurrent && _queue.isNotEmpty) {
      final job = _queue.removeFirst();
      _activeLoads++;
      _runJob(job);
    }
  }

  Future<void> _runJob(_PendingFrameJob job) async {
    try {
      final bytes = await _loader(
        videoPath: job.videoPath,
        timeMs: job.timeMs,
      );
      if (bytes != null && bytes.isNotEmpty) {
        _insert(job.key, bytes);
      }
      if (!job.completer.isCompleted) {
        job.completer.complete(bytes);
      }
    } catch (_) {
      if (!job.completer.isCompleted) {
        job.completer.complete(null);
      }
    } finally {
      _inFlight.remove(job.key);
      _activeLoads--;
      _pumpQueue();
    }
  }

  void _insert(String key, Uint8List bytes) {
    _cache.remove(key);
    _cache[key] = bytes;
    while (_cache.length > maxEntries) {
      _cache.remove(_cache.keys.first);
    }
  }

  /// Current number of cached frame entries (for diagnostics & tests).
  int get length => _cache.length;

  /// Clears all cached frames.
  void clear() {
    _cache.clear();
  }
}

class _PendingFrameJob {
  const _PendingFrameJob({
    required this.key,
    required this.videoPath,
    required this.timeMs,
    required this.completer,
  });

  final String key;
  final String videoPath;
  final int timeMs;
  final Completer<Uint8List?> completer;
}
