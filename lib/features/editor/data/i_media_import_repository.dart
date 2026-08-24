// Contract for importing gallery videos into a project sandbox.

import '../../../core/api/api_result.dart';
import '../../projects/models/video_clip.dart';

/// Picks gallery videos, copies them locally, and returns [VideoClip] metadata.
abstract class IMediaImportRepository {
  /// Opens the gallery picker and imports one or more videos for [projectId].
  ///
  /// Appends after [existingClips] on the timeline. Returns [Failure] with
  /// code `CANCELLED` when the user dismisses the picker.
  Future<Result<List<VideoClip>>> importVideosFromGallery({
    required String projectId,
    required List<VideoClip> existingClips,
  });

  /// Imports a single video file already on disk into [projectId].
  Future<Result<VideoClip>> importVideoFromPath({
    required String projectId,
    required String sourcePath,
    required String displayName,
    required List<VideoClip> existingClips,
  });
}
