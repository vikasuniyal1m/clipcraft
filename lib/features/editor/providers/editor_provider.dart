// Riverpod wiring for the editor feature.

import 'dart:ui' show Size;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ai/llm_repository.dart';
import '../../../core/ai/tts_repository.dart';
import '../../../core/api/api_result.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/models/audio_track.dart';
import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../../projects/models/preview_look.dart';
import '../../projects/providers/projects_provider.dart';
import '../data/audio_extract_repository.dart';
import '../data/audio_record_repository.dart';
import '../data/i_audio_extract_repository.dart';
import '../data/i_audio_record_repository.dart';
import '../data/i_media_import_repository.dart';
import '../data/i_music_import_repository.dart';
import '../data/i_speech_to_text_repository.dart';
import '../data/i_sticker_import_repository.dart';
import '../data/speech_to_text_repository.dart';
import '../data/media_import_repository.dart';
import '../data/music_import_repository.dart';
import '../data/sticker_import_repository.dart';
import '../models/trim_preview_range.dart';


/// Exposes [IMediaImportRepository].
final mediaImportRepositoryProvider = Provider<IMediaImportRepository>((ref) {
  return MediaImportRepository();
});

/// Exposes [IMusicImportRepository].
final musicImportRepositoryProvider = Provider<IMusicImportRepository>((ref) {
  return const MusicImportRepository();
});

/// Exposes [IAudioRecordRepository].
final audioRecordRepositoryProvider = Provider<IAudioRecordRepository>((ref) {
  return const AudioRecordRepository();
});

/// Exposes [IAudioExtractRepository].
final audioExtractRepositoryProvider = Provider<IAudioExtractRepository>((ref) {
  return const AudioExtractRepository();
});

/// Exposes [ISpeechToTextRepository] used by Auto Caption.
final speechToTextRepositoryProvider =
    Provider<ISpeechToTextRepository>((ref) {
  return SpeechToTextRepository();
});

/// Exposes [LlmRepository] (Genkit flows) for share / rewrite / Ask AI / story.
final llmRepositoryProvider = Provider<LlmRepository>((ref) {
  return LlmRepository();
});

/// Exposes [TtsRepository] for AI Voice.
final ttsRepositoryProvider = Provider<TtsRepository>((ref) {
  return TtsRepository();
});

/// Exposes [IStickerImportRepository].
final stickerImportRepositoryProvider = Provider<IStickerImportRepository>((ref) {
  return StickerImportRepository();
});


/// Live trim range while adjusting sliders (keyed by clip id).
final trimPreviewProvider =
    StateProvider.autoDispose.family<TrimPreviewRange?, String>(
  (ref, clipId) => null,
);

/// Loads a single [EditorProject] for the editor route.
final editorProjectProvider =
    FutureProvider.autoDispose.family<EditorProject, String>((ref, id) async {
  final result = await ref.read(projectRepositoryProvider).getProject(id);
  switch (result) {
    case Success(:final data):
      return data;
    case Failure(:final message, :final code):
      throw FailureException(message: message, code: code);
  }
});

/// Index of the clip selected in the timeline for [projectId].
final selectedClipIndexProvider =
    StateProvider.autoDispose.family<int, String>((ref, projectId) => 0);

/// Selected audio clip id on the timeline for [projectId], or null.
final selectedAudioTrackIdProvider =
    StateProvider.autoDispose.family<String?, String>((ref, projectId) => null);

/// Selected text layer id on the timeline for [projectId], or null.
final selectedTextLayerIdProvider =
    StateProvider.autoDispose.family<String?, String>((ref, projectId) => null);

/// Selected sticker layer id on the timeline for [projectId], or null.
final selectedStickerLayerIdProvider =
    StateProvider.autoDispose.family<String?, String>((ref, projectId) => null);

/// Selected PIP layer id for [projectId], or null.
final selectedPipLayerIdProvider =
    StateProvider.autoDispose.family<String?, String>((ref, projectId) => null);

/// In-progress sticker clip while dragging or trimming on the timeline.
final liveStickerTimelineLayerProvider =
    StateProvider<StickerLayer?>((ref) => null);

/// Live text layer while dragging or scrubbing style/transform sliders.
final liveTextLayerProvider = StateProvider<TextLayer?>((ref) => null);

/// Size (logical px) of the on-screen preview canvas that text/stickers are
/// positioned in. Export reads it so overlays land where they were placed.
final editorPreviewCanvasSizeProvider = StateProvider<Size?>((ref) => null);

/// One-shot / looping demo while browsing Text or Sticker Animation options.
class LayerAnimationDemo {
  const LayerAnimationDemo({
    required this.layerId,
    required this.phase,
    required this.startedAtMs,
    required this.durationMs,
  });

  final String layerId;

  /// `in`, `out`, or `loop`.
  final String phase;
  final int startedAtMs;
  final int durationMs;
}

/// Preview-only text animation demo (not persisted).
final textAnimationDemoProvider =
    StateProvider<LayerAnimationDemo?>((ref) => null);

/// Preview-only sticker animation demo (not persisted).
final stickerAnimationDemoProvider =
    StateProvider<LayerAnimationDemo?>((ref) => null);

/// Expanded audio waveform lanes (collapsed by default).
final audioLanesExpandedProvider = StateProvider<bool>((ref) => false);

/// True when the original video soundtrack (Track 1) is selected.
final selectedOriginalAudioProvider =
    StateProvider.autoDispose.family<bool, String>((ref, projectId) => false);

/// Brief highlight after extract-audio lands on Track 1.
final highlightedAudioTrackIdProvider = StateProvider<String?>((ref) => null);

/// Live voice take being recorded — drawn as a growing ghost clip on the
/// voice lane so the user sees it land at the playhead in real time.
class LiveVoiceRecording {
  /// Creates a live voice recording preview.
  const LiveVoiceRecording({
    required this.startMs,
    required this.elapsedMs,
    this.stopped = false,
  });

  /// Timeline position where the take started (playhead at record tap).
  final int startMs;

  /// Recorded length so far.
  final int elapsedMs;

  /// True once recording stopped but the take is not saved yet.
  final bool stopped;

  /// Copy with overrides.
  LiveVoiceRecording copyWith({int? startMs, int? elapsedMs, bool? stopped}) {
    return LiveVoiceRecording(
      startMs: startMs ?? this.startMs,
      elapsedMs: elapsedMs ?? this.elapsedMs,
      stopped: stopped ?? this.stopped,
    );
  }
}

/// Active voice take preview (null when not recording).
final liveVoiceRecordingProvider =
    StateProvider<LiveVoiceRecording?>((ref) => null);

/// Temporary visual effect id while browsing Effects (null = none).
final pendingVisualEffectProvider = StateProvider<String?>((ref) => null);

/// Draft color look while Filter panel is open (legacy project-wide; effects).
final draftPreviewLookProvider = StateProvider<PreviewLook?>((ref) => null);

/// Live per-clip filter + adjustments while the Filter panel is open.
final draftClipFilterProvider = StateProvider<ClipFilterState?>((ref) => null);

/// Live per-clip tint while the Adjust tab tint slider is moving.
@Deprecated('Use draftClipFilterProvider')
final draftClipTintProvider = StateProvider<double?>((ref) => null);

/// Non-persisted mix levels while volume sliders are dragging.
class LiveMixDraft {
  const LiveMixDraft({
    this.originalVolume,
    this.originalMuted,
    this.trackVolumes = const {},
  });

  final double? originalVolume;
  final bool? originalMuted;
  final Map<String, double> trackVolumes;

  LiveMixDraft copyWith({
    double? originalVolume,
    bool? originalMuted,
    Map<String, double>? trackVolumes,
  }) {
    return LiveMixDraft(
      originalVolume: originalVolume ?? this.originalVolume,
      originalMuted: originalMuted ?? this.originalMuted,
      trackVolumes: trackVolumes ?? this.trackVolumes,
    );
  }

  LiveMixDraft withTrackVolume(String trackId, double volume) {
    return copyWith(trackVolumes: {...trackVolumes, trackId: volume});
  }
}

/// Live original / track gain while mix sliders move (cleared on panel close).
final liveMixDraftProvider = StateProvider<LiveMixDraft?>((ref) => null);

/// Effective original soundtrack gain for preview playback.
double resolveOriginalPlaybackVolume(
  EditorProject project,
  LiveMixDraft? draft,
) {
  final muted = draft?.originalMuted ?? project.originalAudioMuted;
  if (muted) return 0;
  final vol = draft?.originalVolume ?? project.originalAudioVolume;
  return vol.clamp(0.0, 1.0);
}

/// Effective track gain for preview playback.
double resolveTrackPlaybackVolume(AudioTrack track, LiveMixDraft? draft) {
  final vol = draft?.trackVolumes[track.id] ?? track.volume;
  return vol.clamp(0.0, 1.0);
}
