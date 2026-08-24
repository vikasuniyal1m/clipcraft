// Contract for importing music / BGM into a project sandbox.

import '../../../core/api/api_result.dart';
import '../../projects/models/audio_track.dart';

/// Picks audio files, copies them locally, and returns [AudioTrack] metadata.
abstract class IMusicImportRepository {
  /// Opens the system file picker for audio and imports into [projectId].
  ///
  /// Returns [Failure] with code `CANCELLED` when the user dismisses.
  Future<Result<AudioTrack>> importMusicFromDevice({
    required String projectId,
    required List<AudioTrack> existingTracks,
    int timelineStartMs = 0,
  });
}
