// Device music picker → sandbox copy → duration probe.

import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/api/api_result.dart';
import '../../projects/models/audio_track.dart';
import 'i_music_import_repository.dart';

/// Imports audio via [FilePicker] into the project media sandbox.
class MusicImportRepository implements IMusicImportRepository {
  /// Creates a [MusicImportRepository].
  const MusicImportRepository();

  static const _audioExtensions = {
    'mp3',
    'm4a',
    'aac',
    'wav',
    'ogg',
    'flac',
    'wma',
  };

  @override
  Future<Result<AudioTrack>> importMusicFromDevice({
    required String projectId,
    required List<AudioTrack> existingTracks,
    int timelineStartMs = 0,
  }) async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: _audioExtensions.toList(),
      );
      if (file == null) {
        return const Failure(
          message: 'No music selected.',
          code: 'CANCELLED',
        );
      }

      final mediaDir = await _mediaDirectory(projectId);
      final trackId = AudioTrack.newId();
      final extension = _normalizedExtension(file.name);
      final targetPath = p.join(mediaDir.path, '$trackId$extension');
      final copied = await _copyPickedFile(file, targetPath);
      if (!copied) {
        return const Failure(
          message: 'Could not copy the selected music file.',
          code: 'INVALID_MEDIA',
        );
      }

      final durationMs = await _probeDurationMs(targetPath);
      if (durationMs <= 0) {
        return const Failure(
          message: 'Could not read music duration.',
          code: 'METADATA_FAILED',
        );
      }

      return Success(
        AudioTrack(
          id: trackId,
          sourcePath: targetPath,
          sourceDurationMs: durationMs,
          trimEndMs: durationMs,
          timelineStartMs: timelineStartMs,
          originalFileName: file.name,
        ),
      );
    } catch (_) {
      return const Failure(
        message: 'Could not import music. Please try again.',
        code: 'IMPORT_FAILED',
      );
    }
  }

  Future<bool> _copyPickedFile(PlatformFile file, String targetPath) async {
    final path = file.path;
    if (path != null && path.isNotEmpty) {
      final source = File(path);
      if (source.existsSync()) {
        await source.copy(targetPath);
        return true;
      }
    }
    try {
      await file.xFile.saveTo(targetPath);
      return File(targetPath).existsSync();
    } catch (_) {
      try {
        final bytes = await file.readAsBytes();
        if (bytes.isEmpty) return false;
        await File(targetPath).writeAsBytes(bytes, flush: true);
        return true;
      } catch (_) {
        return false;
      }
    }
  }

  Future<Directory> _mediaDirectory(String projectId) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir =
        Directory(p.join(docs.path, 'editor_media', projectId, 'audio'));
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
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
    } finally {
      await player.dispose();
    }
  }

  String _normalizedExtension(String path) {
    final ext = p.extension(path).toLowerCase();
    if (ext.length > 1 && _audioExtensions.contains(ext.substring(1))) {
      return ext;
    }
    return '.mp3';
  }
}
