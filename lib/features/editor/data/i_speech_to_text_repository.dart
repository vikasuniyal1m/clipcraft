// Contract for turning an audio file into timed caption cues.

import '../../../core/api/api_result.dart';
import '../models/caption_cue.dart';

/// Transcribes audio into timestamped [CaptionCue]s.
abstract class ISpeechToTextRepository {
  /// Whether the engine is configured and can be called.
  ///
  /// The UI uses this to explain setup instead of failing mid-run.
  bool get isConfigured;

  /// Transcribes the audio at [audioPath].
  ///
  /// [languageCode] is an ISO-639-1 hint (e.g. `en`, `hi`); pass `null` to let
  /// the engine auto-detect. [audioDurationMs] lets the repository spread text
  /// over time when the engine returns no per-segment timings. Returned cue
  /// timestamps are relative to the start of the audio file, not the timeline.
  Future<Result<List<CaptionCue>>> transcribe({
    required String audioPath,
    required int audioDurationMs,
    String? languageCode,
  });
}
