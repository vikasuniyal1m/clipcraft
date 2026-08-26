// Contract: copy a recorded file into the project sandbox as an [AudioTrack].

import '../../../core/api/api_result.dart';
import '../../projects/models/audio_track.dart';

/// Turns a local recording into a persisted [AudioTrack].
abstract class IAudioRecordRepository {
  /// Copies [recordedPath] into [projectId]'s media folder.
  ///
  /// [timelineStartMs] is the playhead. [fallbackDurationMs] is used when
  /// duration probing fails.
  Future<Result<AudioTrack>> importRecordedFile({
    required String projectId,
    required String recordedPath,
    required int timelineStartMs,
    int? fallbackDurationMs,
  });
}
