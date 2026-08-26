// Loads audio waveform peaks via PVE (mobile/macOS) or FFmpeg (fallback).

import 'dart:io';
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

  /// Returns cached or freshly generated peaks for [sourcePath].
  Future<WaveformPeaks> loadPeaks(String sourcePath) async {
    final path = sourcePath.trim();
    if (path.isEmpty) {
      return WaveformPeaks.empty;
    }

    final cached = _cache[path];
    if (cached != null) return cached;

    WaveformPeaks result;
    try {
      if (_pveWaveformSupported) {
        result = await _loadWithPve(path);
      } else {
        result = await _loadWithFfmpeg(path);
      }
    } catch (_) {
      try {
        result = await _loadWithFfmpeg(path);
      } catch (_) {
        result = WaveformPeaks.empty;
      }
    }

    if (result.peaks.isNotEmpty) {
      _cache[path] = result;
    }
    return result;
  }

  void clearCache() => _cache.clear();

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
      final peaks = peaksFromPcmS16le(
        pcmBytes: bytes,
        sampleRate: sampleRate,
        samplesPerSecond: kWaveformSamplesPerSecond,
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
