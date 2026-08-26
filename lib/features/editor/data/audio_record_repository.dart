// Copies a voice take into the project sandbox and probes duration.

import 'dart:async';
import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/api/api_result.dart';
import '../../projects/models/audio_track.dart';
import '../utils/timeline_layout.dart';
import 'i_audio_record_repository.dart';

/// Sandbox import for Audio → Record takes.
class AudioRecordRepository implements IAudioRecordRepository {
  /// Creates an [AudioRecordRepository].
  const AudioRecordRepository();

  @override
  Future<Result<AudioTrack>> importRecordedFile({
    required String projectId,
    required String recordedPath,
    required int timelineStartMs,
    int? fallbackDurationMs,
  }) async {
    try {
      final source = File(recordedPath);
      if (!source.existsSync() || source.lengthSync() <= 44) {
        return const Failure(
          message: 'Recording is empty. Please try again.',
          code: 'RECORD_EMPTY',
        );
      }

      final docs = await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(docs.path, 'editor_media', projectId, 'audio'));
      if (!dir.existsSync()) {
        await dir.create(recursive: true);
      }

      final id = AudioTrack.newId();
      var ext = p.extension(recordedPath).toLowerCase();
      if (ext != '.wav' && ext != '.m4a' && ext != '.aac') {
        ext = '.wav';
      }
      final targetPath = p.join(dir.path, '$id$ext');
      await source.copy(targetPath);

      var durationMs = await _probeDurationMs(targetPath);
      if (durationMs <= 0) {
        durationMs = fallbackDurationMs ?? 0;
      }
      if (durationMs < 200) {
        return const Failure(
          message: 'Recording is too short. Hold a bit longer.',
          code: 'RECORD_TOO_SHORT',
        );
      }

      return Success(
        AudioTrack(
          id: id,
          sourcePath: targetPath,
          sourceDurationMs: durationMs,
          trimEndMs: durationMs,
          timelineStartMs: clampAudioTimelineStartMs(timelineStartMs),
          originalFileName: 'Voice recording',
        ),
      );
    } catch (_) {
      return const Failure(
        message: 'Could not save the recording. Please try again.',
        code: 'RECORD_SAVE_FAILED',
      );
    }
  }

  Future<int> _probeDurationMs(String path) async {
    final player = AudioPlayer();
    try {
      final duration = await player
          .setFilePath(path)
          .timeout(const Duration(seconds: 8));
      return duration?.inMilliseconds ?? 0;
    } on TimeoutException {
      return 0;
    } catch (_) {
      return 0;
    } finally {
      await player.dispose();
    }
  }
}
