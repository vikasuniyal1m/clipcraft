// Contract: pull audio from a video clip into a sandbox [AudioTrack].

import '../../../core/api/api_result.dart';
import '../../projects/models/audio_track.dart';
import '../../projects/models/video_clip.dart';

/// Extracts the audio stream of a [VideoClip].
abstract class IAudioExtractRepository {
  /// Writes AAC audio for [clip] under [projectId].
  ///
  /// [onProgress] is 0…1 while FFmpeg reports time.
  Future<Result<AudioTrack>> extractFromClip({
    required String projectId,
    required VideoClip clip,
    void Function(double progress)? onProgress,
  });
}
