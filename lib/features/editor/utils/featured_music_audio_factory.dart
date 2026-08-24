// Writes a short PCM WAV tone into the project sandbox (Featured Music add).

import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../projects/models/audio_track.dart';

/// Builds a lightweight WAV file so Featured songs can be added without a CDN.
class FeaturedMusicAudioFactory {
  /// Creates a sandbox [AudioTrack] named [title] with a soft tone WAV.
  static Future<AudioTrack> createToneTrack({
    required String projectId,
    required String title,
    required int durationMs,
    int timelineStartMs = 0,
  }) async {
    final clampedMs = durationMs.clamp(3000, 180000);
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'editor_media', projectId, 'audio'));
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }

    final id = AudioTrack.newId();
    final path = p.join(dir.path, '$id.wav');
    await File(path).writeAsBytes(_buildToneWav(clampedMs), flush: true);

    return AudioTrack(
      id: id,
      sourcePath: path,
      sourceDurationMs: clampedMs,
      trimEndMs: clampedMs,
      timelineStartMs: timelineStartMs,
      originalFileName: title,
    );
  }

  static Uint8List _buildToneWav(int durationMs) {
    const sampleRate = 22050;
    const numChannels = 1;
    const bitsPerSample = 16;
    final sampleCount = (sampleRate * durationMs / 1000).round();
    final dataSize = sampleCount * numChannels * (bitsPerSample ~/ 8);
    final bytes = BytesBuilder();

    void writeString(String s) => bytes.add(s.codeUnits);
    void writeUint32(int v) {
      bytes.add([v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff]);
    }

    void writeUint16(int v) {
      bytes.add([v & 0xff, (v >> 8) & 0xff]);
    }

    writeString('RIFF');
    writeUint32(36 + dataSize);
    writeString('WAVE');
    writeString('fmt ');
    writeUint32(16);
    writeUint16(1);
    writeUint16(numChannels);
    writeUint32(sampleRate);
    writeUint32(sampleRate * numChannels * bitsPerSample ~/ 8);
    writeUint16(numChannels * bitsPerSample ~/ 8);
    writeUint16(bitsPerSample);
    writeString('data');
    writeUint32(dataSize);

    // Soft A4 tone with gentle amplitude envelope (demo BGM placeholder).
    const freq = 440.0;
    for (var i = 0; i < sampleCount; i++) {
      final t = i / sampleRate;
      final env = math.sin((i / sampleCount) * math.pi).clamp(0.0, 1.0);
      final sample = (math.sin(2 * math.pi * freq * t) * 0.18 * env * 32767)
          .round()
          .clamp(-32768, 32767);
      writeUint16(sample & 0xffff);
    }

    return bytes.toBytes();
  }
}
