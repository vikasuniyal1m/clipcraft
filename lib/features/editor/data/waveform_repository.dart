// Loads audio waveform peaks via PVE (mobile/macOS) or FFmpeg (fallback).

import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pro_video_editor/pro_video_editor.dart' as pve;

import '../utils/waveform_peaks.dart';

/// Loads normalized mono peaks for [sourcePath].
class WaveformRepository {
  WaveformRepository();

  final Map<String, WaveformPeaks> _cache = {};

  static const _maxCachedTracks = 24;

  void _remember(String path, WaveformPeaks value) {
    _cache.remove(path);
    _cache[path] = value;
    while (_cache.length > _maxCachedTracks) {
      _cache.remove(_cache.keys.first);
    }
  }
  final Map<String, Future<WaveformPeaks>> _inFlight = {};

  /// Gives up on the native generator after this and falls back to FFmpeg.
  ///
  /// The Android generator runs on its own thread and can die there without
  /// ever answering — it throws while reading the track format, before any
  /// decoding starts. So a failure shows up as silence on the channel, and the
  /// only way to notice is to stop waiting. Kept short because a working
  /// generator answers quickly; a stalled one blocks the whole waveform UI.
  static const _pveTimeout = Duration(seconds: 8);

  /// Upper bound on the FFmpeg fallback decode.
  static const _ffmpegTimeout = Duration(seconds: 45);

  /// Returns cached or freshly generated peaks for [sourcePath].
  ///
  /// Concurrent calls for the same path share one decode.
  Future<WaveformPeaks> loadPeaks(String sourcePath) {
    final path = sourcePath.trim();
    if (path.isEmpty) {
      return Future.value(WaveformPeaks.empty);
    }

    final cached = _cache[path];
    if (cached != null) return Future.value(cached);

    return _inFlight.putIfAbsent(
      path,
      () => _generate(path).whenComplete(() => _inFlight.remove(path)),
    );
  }

  Future<WaveformPeaks> _generate(String path) async {
    if (_pveWaveformSupported) {
      final native = await _tryPve(path);
      if (native != null) {
        _remember(path, native);
        return native;
      }
    }

    // Only successes are cached, so a source that fails once can be retried.
    try {
      final result = await _loadWithFfmpeg(path).timeout(_ffmpegTimeout);
      if (result.isUsable) _remember(path, result);
      return result;
    } catch (_) {
      return WaveformPeaks.empty;
    }
  }

  /// Native peaks, or null when the generator failed, stalled, or returned
  /// something unusable — all of which mean we should try FFmpeg instead.
  Future<WaveformPeaks?> _tryPve(String path) async {
    try {
      final result = await _loadWithPve(path).timeout(_pveTimeout);
      return result.isUsable ? result : null;
    } catch (_) {
      return null;
    }
  }

  void clearCache() {
    _cache.clear();
    _inFlight.clear();
  }

  bool get _pveWaveformSupported =>
      Platform.isAndroid || Platform.isIOS || Platform.isMacOS;

  Future<WaveformPeaks> _loadWithPve(String path) async {
    final data = await pve.ProVideoEditor.instance.getWaveform(
      pve.WaveformConfigs(
        video: pve.EditorVideo.file(path),
        resolution: pve.WaveformResolution.medium,
      ),
    );
    final left = data.leftChannel;
    final right = data.rightChannel;
    final mono = Float32List(left.length);
    for (var i = 0; i < left.length; i++) {
      final r = right != null && i < right.length ? right[i] : left[i];
      mono[i] = left[i] > r ? left[i] : r;
    }
    return WaveformPeaks(
      peaks: mono,
      durationMs: data.duration.inMilliseconds,
      samplesPerSecond: data.samplesPerSecond,
    );
  }

  Future<WaveformPeaks> _loadWithFfmpeg(String path) async {
    if (!File(path).existsSync()) {
      return WaveformPeaks.empty;
    }

    const sampleRate = 8000;
    final tmp = await getTemporaryDirectory();
    final pcmPath = p.join(
      tmp.path,
      'wf_${path.hashCode.abs()}_${DateTime.now().microsecondsSinceEpoch}.pcm',
    );

    final quotedIn = _quote(path);
    final quotedOut = _quote(pcmPath);
    final command =
        '-y -i $quotedIn -vn -ac 1 -ar $sampleRate -f s16le -acodec pcm_s16le $quotedOut';

    final session = await FFmpegKit.execute(command);
    final code = await session.getReturnCode();
    final pcmFile = File(pcmPath);
    try {
      if (!ReturnCode.isSuccess(code) || !pcmFile.existsSync()) {
        return WaveformPeaks.empty;
      }
      final bytes = await pcmFile.readAsBytes();
      final peaks = await Isolate.run(
        () => peaksFromPcmS16le(
          pcmBytes: bytes,
          sampleRate: sampleRate,
          samplesPerSecond: kWaveformSamplesPerSecond,
        ),
      );
      final durationMs =
          ((bytes.length ~/ 2) / sampleRate * 1000).round();
      return WaveformPeaks(
        peaks: peaks,
        durationMs: durationMs,
        samplesPerSecond: kWaveformSamplesPerSecond,
      );
    } finally {
      if (pcmFile.existsSync()) {
        try {
          await pcmFile.delete();
        } catch (_) {}
      }
    }
  }

  String _quote(String path) {
    if (Platform.isWindows) {
      return '"${path.replaceAll('"', r'\"')}"';
    }
    return "'${path.replaceAll("'", r"'\''")}'";
  }
}
