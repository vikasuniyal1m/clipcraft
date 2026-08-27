// Gallery video picker → sandbox copy → duration probe → thumbnail.

import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:video_player/video_player.dart';
import 'package:get_thumbnail_video/index.dart';
import 'package:get_thumbnail_video/video_thumbnail.dart';

import '../../../core/api/api_result.dart';
import '../../../core/services/permission_service.dart';
import '../../projects/models/video_clip.dart';
import 'i_media_import_repository.dart';

/// Imports videos using [ImagePicker] and stores copies under app documents.
class MediaImportRepository implements IMediaImportRepository {
  /// Creates a [MediaImportRepository].
  MediaImportRepository({
    ImagePicker? picker,
    PermissionService? permissionService,
  })  : _picker = picker ?? ImagePicker(),
        _permissions = permissionService ?? const PermissionService();

  final ImagePicker _picker;
  final PermissionService _permissions;

  static const _videoExtensions = {
    '.mp4',
    '.mov',
    '.m4v',
    '.avi',
    '.mkv',
    '.webm',
    '.3gp',
  };

  @override
  Future<Result<List<VideoClip>>> importVideosFromGallery({
    required String projectId,
    required List<VideoClip> existingClips,
  }) async {
    final permission = await _permissions.prepareSystemMediaPicker(
      includeVideo: true,
      includePhoto: false,
    );
    switch (permission) {
      case Failure(:final message, :final code):
        return Failure(message: message, code: code);
      case Success(:final data):
        if (!data) {
          return const Failure(
            message: 'Gallery access is required to import videos.',
            code: 'PERMISSION_DENIED',
          );
        }
    }

    try {
      final picked = await _picker.pickMultipleMedia(
        // System Photo Picker — extra EXIF needs ACCESS_MEDIA_LOCATION.
        requestFullMetadata: false,
      );
      if (picked.isEmpty) {
        return const Failure(
          message: 'No videos selected.',
          code: 'CANCELLED',
        );
      }

      final videos = picked.where((file) => _isVideoFile(file)).toList();
      if (videos.isEmpty) {
        return const Failure(
          message: 'Please select video files only.',
          code: 'INVALID_MEDIA',
        );
      }

      final mediaDir = await _mediaDirectory(projectId);
      var timelineCursorMs = 0;
      if (existingClips.isNotEmpty) {
        timelineCursorMs = existingClips
            .map((clip) => clip.timelineStartMs + clip.visibleDurationMs)
            .reduce((a, b) => a > b ? a : b);
      }

      final imported = <VideoClip>[];
      for (final file in videos) {
        final clipResult = await _importSingleFile(
          picked: file,
          projectId: projectId,
          mediaDir: mediaDir,
          timelineStartMs: timelineCursorMs,
        );
        switch (clipResult) {
          case Failure(:final message, :final code):
            return Failure(message: message, code: code);
          case Success(:final data):
            imported.add(data);
            timelineCursorMs += data.visibleDurationMs;
        }
      }

      return Success(imported);
    } catch (_) {
      return const Failure(
        message: 'Could not import videos. Please try again.',
        code: 'IMPORT_FAILED',
      );
    }
  }

  @override
  Future<Result<VideoClip>> importVideoFromPath({
    required String projectId,
    required String sourcePath,
    required String displayName,
    required List<VideoClip> existingClips,
  }) async {
    try {
      var timelineCursorMs = 0;
      if (existingClips.isNotEmpty) {
        timelineCursorMs = existingClips
            .map((clip) => clip.timelineStartMs + clip.visibleDurationMs)
            .reduce((a, b) => a > b ? a : b);
      }
      final mediaDir = await _mediaDirectory(projectId);
      return await _importSingleFile(
        picked: XFile(sourcePath, name: displayName),
        projectId: projectId,
        mediaDir: mediaDir,
        timelineStartMs: timelineCursorMs,
      );
    } catch (_) {
      return const Failure(
        message: 'Could not import video.',
        code: 'IMPORT_FAILED',
      );
    }
  }

  Future<Result<VideoClip>> _importSingleFile({
    required XFile picked,
    required String projectId,
    required Directory mediaDir,
    required int timelineStartMs,
  }) async {
    try {
      final clipId = VideoClip.newId();
      final extension = _normalizedVideoExtension(picked.path);
      final targetPath = p.join(mediaDir.path, '$clipId$extension');
      await File(picked.path).copy(targetPath);

      final durationMs = await _probeDurationMs(targetPath);
      if (durationMs <= 0) {
        return const Failure(
          message: 'Could not read video duration.',
          code: 'METADATA_FAILED',
        );
      }

      final thumbnailPath = await _generateThumbnail(
        videoPath: targetPath,
        projectId: projectId,
        clipId: clipId,
      );

      return Success(
        VideoClip(
          id: clipId,
          sourcePath: targetPath,
          sourceDurationMs: durationMs,
          trimEndMs: durationMs,
          timelineStartMs: timelineStartMs,
          thumbnailPath: thumbnailPath,
          originalFileName: p.basename(picked.path),
        ),
      );
    } catch (_) {
      return const Failure(
        message: 'Could not copy video into the project.',
        code: 'COPY_FAILED',
      );
    }
  }

  Future<Directory> _mediaDirectory(String projectId) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'editor_media', projectId));
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> _thumbnailDirectory(String projectId) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'editor_thumbs', projectId));
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<int> _probeDurationMs(String path) async {
    final controller = VideoPlayerController.file(File(path));
    try {
      await controller.initialize();
      return controller.value.duration.inMilliseconds;
    } finally {
      await controller.dispose();
    }
  }

  Future<String?> _generateThumbnail({
    required String videoPath,
    required String projectId,
    required String clipId,
  }) async {
    try {
      final thumbDir = await _thumbnailDirectory(projectId);
      final file = await VideoThumbnail.thumbnailFile(
        video: videoPath,
        thumbnailPath: thumbDir.path,
        imageFormat: ImageFormat.JPEG,
        maxWidth: 256,
        quality: 70,
        timeMs: 0,
      );
      return file.path;
    } catch (_) {
      return null;
    }
  }

  bool _isVideoFile(XFile file) {
    final mime = file.mimeType?.toLowerCase();
    if (mime != null && mime.startsWith('video/')) return true;
    return _videoExtensions.contains(p.extension(file.path).toLowerCase());
  }

  String _normalizedVideoExtension(String path) {
    final ext = p.extension(path).toLowerCase();
    if (_videoExtensions.contains(ext)) return ext;
    return '.mp4';
  }
}
