// Riverpod providers for timeline waveform peaks.

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/waveform_repository.dart';
import '../utils/waveform_peaks.dart';

/// Shared [WaveformRepository] (in-memory path cache).
final waveformRepositoryProvider = Provider<WaveformRepository>((ref) {
  return WaveformRepository();
});

/// Identifies a trimmed waveform slice for caching.
@immutable
class WaveformSliceKey {
  const WaveformSliceKey({
    required this.path,
    required this.trimStartMs,
    required this.trimEndMs,
  });

  final String path;
  final int trimStartMs;
  final int trimEndMs;

  @override
  bool operator ==(Object other) {
    return other is WaveformSliceKey &&
        other.path == path &&
        other.trimStartMs == trimStartMs &&
        other.trimEndMs == trimEndMs;
  }

  @override
  int get hashCode => Object.hash(path, trimStartMs, trimEndMs);
}

/// Full-file peaks for [sourcePath].
final sourceWaveformProvider =
    FutureProvider.autoDispose.family<WaveformPeaks, String>((ref, path) async {
  if (path.trim().isEmpty) {
    return WaveformPeaks.empty;
  }
  return ref.watch(waveformRepositoryProvider).loadPeaks(path);
});

/// Peaks for a trimmed source window.
final waveformSliceProvider =
    FutureProvider.autoDispose.family<Float32List, WaveformSliceKey>(
  (ref, key) async {
    final full = await ref.watch(sourceWaveformProvider(key.path).future);
    return sliceWaveformPeaks(
      source: full,
      trimStartMs: key.trimStartMs,
      trimEndMs: key.trimEndMs,
    );
  },
);

/// Concatenated peaks for original video-audio (paths joined with trim spans).
///
/// [key] format: `path|start|end;path|start|end;...`
final originalAudioWaveformKeyProvider =
    FutureProvider.autoDispose.family<Float32List, String>((ref, key) async {
  if (key.isEmpty) return Float32List(0);
  final parts = <double>[];
  for (final segment in key.split(';')) {
    if (segment.isEmpty) continue;
    final bits = segment.split('|');
    if (bits.length != 3) continue;
    final path = bits[0];
    final start = int.tryParse(bits[1]) ?? 0;
    final end = int.tryParse(bits[2]) ?? 0;
    final sliced = await ref.watch(
      waveformSliceProvider(
        WaveformSliceKey(path: path, trimStartMs: start, trimEndMs: end),
      ).future,
    );
    parts.addAll(sliced);
  }
  return Float32List.fromList(parts);
});

/// Builds the cache key for original-lane waveform from video clips.
String originalAudioWaveformKey(Iterable<({String path, int start, int end})> clips) {
  return clips
      .map((c) => '${c.path}|${c.start}|${c.end}')
      .join(';');
}
