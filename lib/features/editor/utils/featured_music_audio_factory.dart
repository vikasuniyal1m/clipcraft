// Writes demo PCM WAV music into the project sandbox (Featured / SFX add).

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../projects/models/audio_track.dart';

/// Builds lightweight WAV demos so Featured songs / SFX can be previewed and added.
///
/// Until a real catalog CDN ships, each [songId] gets a distinct multi-tone loop
/// whose length matches the catalog duration (clamped for size).
class FeaturedMusicAudioFactory {
  /// Soft upper bound so add/preview stay responsive on low-end devices.
  static const int maxGeneratedMs = 45000;

  /// Soft lower bound for usable clips.
  static const int minGeneratedMs = 400;

  static final Map<String, String> _pathCache = <String, String>{};

  /// Cached WAV path for preview/add of a catalog item.
  static Future<String> tonePathFor({
    required String songId,
    required int durationMs,
  }) async {
    final ms = _clampDurationMs(durationMs);
    final cacheKey = '$songId:$ms';
    final existing = _pathCache[cacheKey];
    if (existing != null && File(existing).existsSync()) {
      return existing;
    }

    final tmp = await getTemporaryDirectory();
    final safeId = songId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final path = p.join(tmp.path, 'clipkit_tone_${safeId}_$ms.wav');
    final file = File(path);
    if (!file.existsSync() || file.lengthSync() <= 44) {
      final bytes = await compute(
        _buildToneWavIsolate,
        _ToneRequest(songId: songId, durationMs: ms),
      );
      await file.writeAsBytes(bytes, flush: true);
    }
    _pathCache[cacheKey] = path;
    return path;
  }

  /// Shared short tone (SFX / legacy callers). Prefer [tonePathFor] for music.
  static Future<String> sharedTonePath() {
    return tonePathFor(songId: 'shared', durationMs: 2000);
  }

  /// Copies a catalog tone into the project sandbox as an [AudioTrack].
  static Future<AudioTrack> createToneTrack({
    required String projectId,
    required String title,
    required int durationMs,
    String songId = 'featured',
    int timelineStartMs = 0,
  }) async {
    final ms = _clampDurationMs(durationMs);
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'editor_media', projectId, 'audio'));
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }

    final id = AudioTrack.newId();
    final path = p.join(dir.path, '$id.wav');
    await File(await tonePathFor(songId: songId, durationMs: ms)).copy(path);

    return AudioTrack(
      id: id,
      sourcePath: path,
      sourceDurationMs: ms,
      trimEndMs: ms,
      timelineStartMs: timelineStartMs,
      originalFileName: title,
    );
  }

  /// Path for in-browser preview of a catalog song.
  static Future<String> previewWavPath({
    required String songId,
    int durationMs = 8000,
  }) {
    return tonePathFor(songId: songId, durationMs: durationMs);
  }

  static int _clampDurationMs(int durationMs) {
    if (durationMs < minGeneratedMs) return minGeneratedMs;
    if (durationMs > maxGeneratedMs) return maxGeneratedMs;
    return durationMs;
  }
}

class _ToneRequest {
  const _ToneRequest({required this.songId, required this.durationMs});

  final String songId;
  final int durationMs;
}

Uint8List _buildToneWavIsolate(_ToneRequest request) {
  return buildFeaturedToneWav(
    request.durationMs,
    seed: request.songId.hashCode,
  );
}

/// Fast PCM WAV with a seed-based multi-tone pattern (demo BGM / SFX).
Uint8List buildFeaturedToneWav(int durationMs, {int seed = 0}) {
  const sampleRate = 16000;
  const numChannels = 1;
  const bitsPerSample = 16;
  final safeMs = durationMs.clamp(
    FeaturedMusicAudioFactory.minGeneratedMs,
    FeaturedMusicAudioFactory.maxGeneratedMs,
  );
  final sampleCount = (sampleRate * safeMs / 1000).round();
  final dataSize = sampleCount * numChannels * (bitsPerSample ~/ 8);
  final bytes = Uint8List(44 + dataSize);
  final view = ByteData.sublistView(bytes);

  void writeString(int offset, String value) {
    for (var i = 0; i < value.length; i++) {
      bytes[offset + i] = value.codeUnitAt(i);
    }
  }

  writeString(0, 'RIFF');
  view.setUint32(4, 36 + dataSize, Endian.little);
  writeString(8, 'WAVE');
  writeString(12, 'fmt ');
  view.setUint32(16, 16, Endian.little);
  view.setUint16(20, 1, Endian.little);
  view.setUint16(22, numChannels, Endian.little);
  view.setUint32(24, sampleRate, Endian.little);
  view.setUint32(28, sampleRate * numChannels * bitsPerSample ~/ 8, Endian.little);
  view.setUint16(32, numChannels * bitsPerSample ~/ 8, Endian.little);
  view.setUint16(34, bitsPerSample, Endian.little);
  writeString(36, 'data');
  view.setUint32(40, dataSize, Endian.little);

  final rng = math.Random(seed.abs());
  final root = 220.0 + (rng.nextInt(8) * 55.0);
  final intervals = <double>[1.0, 5 / 4, 3 / 2, 2.0];
  final beatHz = 1.6 + (rng.nextInt(6) * 0.25);
  final soft = seed == 0;

  var offset = 44;
  for (var i = 0; i < sampleCount; i++) {
    final t = i / sampleRate;
    final beat = (0.55 + 0.45 * math.sin(2 * math.pi * beatHz * t)).clamp(0.2, 1.0);
    final chord =
        intervals[(i ~/ (sampleRate ~/ 2)) % intervals.length];
    final freq = root * chord;
    final harmonic = math.sin(2 * math.pi * freq * 2 * t) * 0.22;
    final fundamental = math.sin(2 * math.pi * freq * t);
    final amp = soft ? 0.16 : 0.2;
    final env = math.min(1.0, t * 8) * math.min(1.0, (safeMs / 1000 - t) * 4);
    final sample = ((fundamental + harmonic) * amp * beat * env * 32767)
        .round()
        .clamp(-32768, 32767);
    view.setInt16(offset, sample, Endian.little);
    offset += 2;
  }

  return bytes;
}
