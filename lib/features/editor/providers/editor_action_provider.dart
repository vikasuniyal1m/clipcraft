// Import and save actions for the video editor.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/ai/caption_share_pack.dart';
import '../../../core/api/api_result.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/widgets/custom_dialog.dart';
import '../../projects/models/audio_track.dart';
import '../../projects/models/chroma_key_state.dart';
import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/clip_transition.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/models/overlay_stack.dart';
import '../../projects/models/preview_look.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/pip_layer.dart';
import '../../projects/models/text_layer.dart';
import '../../projects/models/clip_keyframe.dart';
import '../../projects/models/clip_marker.dart';
import '../../projects/models/video_clip.dart';
import '../../projects/providers/projects_provider.dart';
import '../models/caption_cue.dart';
import '../models/intro_outro_pack.dart';
import '../models/viral_edit_template.dart';
import '../utils/caption_audio_bake.dart';
import '../utils/export_thumbnail.dart';
import '../utils/featured_music_audio_factory.dart';
import '../utils/freeze_frame_bake.dart';
import '../utils/nested_sequence.dart';
import '../utils/script_to_timeline.dart';
import '../../export/utils/clip_crop_export_mapper.dart';
import '../ml/reframe_face_processor.dart';
import '../ml/video_magic_erase_processor.dart';
import '../ml/video_person_cutout_processor.dart';
import '../ml/video_pose_track_processor.dart';
import '../ml/video_privacy_blur_processor.dart';
import '../../projects/models/motion_track_point.dart';
import '../../photo/ml/selfie_cutout_processor.dart';
import '../../photo/models/doodle_stroke.dart';
import '../utils/beat_detect.dart';
import '../utils/auto_color_grade.dart';
import '../utils/match_color.dart' as match_color;
import '../utils/reverse_clip_bake.dart';
import '../utils/ripple_overlays.dart';
import '../utils/slow_mo_clip_bake.dart';
import '../utils/stabilize_clip_bake.dart';
import '../utils/scene_detect.dart';
import '../utils/silence_detect.dart';
import '../utils/timeline_layout.dart';
import 'editor_history_provider.dart';
import 'editor_provider.dart';

/// Editor mutations (import videos, future trim/export).
final editorActionProvider =
    AsyncNotifierProvider<EditorActionNotifier, void>(
  EditorActionNotifier.new,
);

/// Handles editor write operations.
class EditorActionNotifier extends AsyncNotifier<void> {
  /// Latest text layers after optimistic writes (avoids disk round-trips /
  /// provider reload lag while dragging).
  final Map<String, List<TextLayer>> _textLayersMemory = {};

  @override
  Future<void> build() async {}

  /// Picks gallery videos, copies to sandbox, and appends clips to [projectId].
  ///
  /// [context] — Optional; shows Open Settings when gallery access is blocked.
  /// Returns `true` on success (including new clips imported).
  Future<bool> importVideos({
    required String projectId,
    BuildContext? context,
  }) async {
    state = const AsyncLoading();

    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        project = data;
    }

    final importResult = await ref
        .read(mediaImportRepositoryProvider)
        .importVideosFromGallery(
          projectId: projectId,
          existingClips: project.videoClips,
        );

    switch (importResult) {
      case Failure(:final message, :final code):
        if (code == 'CANCELLED') {
          state = const AsyncData(null);
          return false;
        }
        if (code == 'PERMISSION_PERMANENTLY_DENIED' &&
            context != null &&
            context.mounted) {
          final open = await showCustomDialog(
            context: context,
            title: 'Gallery access needed',
            message:
                'Video library permission is turned off. Open Settings to '
                'allow full access, or try again — the system picker may still work.',
            confirmLabel: 'Open Settings',
            cancelLabel: 'Not now',
          );
          if (open == true) {
            await const PermissionService().openAppSettingsPage();
          }
        }
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        if (data.isEmpty) {
          state = const AsyncData(null);
          return false;
        }
        final updated = project.copyWith(
          videoClips: [...project.videoClips, ...data],
        );
        final saveResult =
            await _persist(projectId, updated);
        switch (saveResult) {
          case Success():
            state = const AsyncData(null);
            ref.invalidate(editorProjectProvider(projectId));
            ref.invalidate(projectsListProvider);
            ref.read(selectedClipIndexProvider(projectId).notifier).state =
                updated.videoClips.length - data.length;
            return true;
          case Failure(:final message, :final code):
            state = AsyncError(
              FailureException(message: message, code: code),
              StackTrace.current,
            );
            return false;
        }
    }
  }

  /// Saves trim in/out for [clipId] and recomputes timeline positions.
  Future<bool> applyTrim({
    required String projectId,
    required String clipId,
    required int trimStartMs,
    required int trimEndMs,
  }) {
    return _enqueueEdit(projectId, () async {
      state = const AsyncLoading();

      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure(:final message, :final code):
          state = AsyncError(
            FailureException(message: message, code: code),
            StackTrace.current,
          );
          return false;
        case Success(:final data):
          final index =
              data.videoClips.indexWhere((clip) => clip.id == clipId);
          if (index < 0) {
            state = AsyncError(
              const FailureException(
                message: 'Clip not found.',
                code: 'NOT_FOUND',
              ),
              StackTrace.current,
            );
            return false;
          }

          final clip = data.videoClips[index];
          final trimmed = clampTrimRange(
            clip: clip,
            startMs: trimStartMs,
            endMs: trimEndMs,
          );

          var next = clip.copyWith(
            trimStartMs: trimmed.startMs,
            trimEndMs: trimmed.endMs,
            clearReversedCachePath: true,
          );
          if (next.reversed) {
            final cache = await bakeReversedClipPreview(
              projectId: projectId,
              clip: next,
            );
            next = next.copyWith(reversedCachePath: cache);
          }

          final updatedClips = List<VideoClip>.from(data.videoClips);
          updatedClips[index] = next;
          final packed = recalculateTimelinePositions(updatedClips);
          final rippled = rippleOverlaysForClipEdit(
            oldClip: clip,
            newClips: packed,
            textLayers: data.textLayers,
            stickerLayers: data.stickerLayers,
            audioTracks: data.audioTracks,
          );

          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(
              videoClips: packed,
              textLayers: rippled.textLayers,
              stickerLayers: rippled.stickerLayers,
              audioTracks: rippled.audioTracks,
            ),
          );

          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              ref.invalidate(editorProjectProvider(projectId));
              ref.read(trimPreviewProvider(clipId).notifier).state = null;
              return true;
            case Failure(:final message, :final code):
              state = AsyncError(
                FailureException(message: message, code: code),
                StackTrace.current,
              );
              return false;
          }
      }
    });
  }

  /// Duplicates [clipId] and inserts the copy after the original on the timeline.
  Future<bool> duplicateClip({
    required String projectId,
    required String clipId,
  }) {
    return _enqueueEdit(projectId, () async {
      state = const AsyncLoading();

      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure(:final message, :final code):
          state = AsyncError(
            FailureException(message: message, code: code),
            StackTrace.current,
          );
          return false;
        case Success(:final data):
          final index =
              data.videoClips.indexWhere((clip) => clip.id == clipId);
          if (index < 0) {
            state = AsyncError(
              const FailureException(
                message: 'Clip not found.',
                code: 'NOT_FOUND',
              ),
              StackTrace.current,
            );
            return false;
          }

          final originalClip = data.videoClips[index];
          final duplicatedClip = originalClip.copyWith(
            id: VideoClip.newId(),
            clearTransition: true,
          );

          final updatedClips = List<VideoClip>.from(data.videoClips);
          updatedClips.insert(index + 1, duplicatedClip);

          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(
              videoClips: recalculateTimelinePositions(updatedClips),
            ),
          );

          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              ref.invalidate(editorProjectProvider(projectId));
              ref.invalidate(projectsListProvider);
              ref.read(selectedClipIndexProvider(projectId).notifier).state =
                  index + 1;
              return true;
            case Failure(:final message, :final code):
              state = AsyncError(
                FailureException(message: message, code: code),
                StackTrace.current,
              );
              return false;
          }
      }
    });
  }

  /// Sets the transition from [clipId] into the following clip.
  Future<bool> applyClipTransition({
    required String projectId,
    required String clipId,
    String? transitionType,
    int transitionDurationMs = 500,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index =
              data.videoClips.indexWhere((clip) => clip.id == clipId);
          if (index < 0 || index >= data.videoClips.length - 1) {
            return false;
          }

          final outgoing = data.videoClips[index];
          final incoming = data.videoClips[index + 1];
          final clear = transitionType == null || transitionType == 'none';
          final duration = clampTransitionDurationMs(
            requestedMs: transitionDurationMs,
            outgoingVisibleMs: outgoing.visibleDurationMs,
            incomingVisibleMs: incoming.visibleDurationMs,
          );

          final updatedClips = List<VideoClip>.from(data.videoClips);
          updatedClips[index] = outgoing.copyWith(
            transitionType: clear ? null : transitionType,
            transitionDurationMs: duration,
            clearTransition: clear,
          );

          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: updatedClips),
          );

          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Removes [clipId] from the project timeline.
  Future<bool> deleteClip({
    required String projectId,
    required String clipId,
  }) {
    return _enqueueEdit(projectId, () async {
      state = const AsyncLoading();

      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure(:final message, :final code):
          state = AsyncError(
            FailureException(message: message, code: code),
            StackTrace.current,
          );
          return false;
        case Success(:final data):
          final remaining =
              data.videoClips.where((clip) => clip.id != clipId).toList();
          if (remaining.length == data.videoClips.length) {
            state = AsyncError(
              const FailureException(
                message: 'Clip not found.',
                code: 'NOT_FOUND',
              ),
              StackTrace.current,
            );
            return false;
          }

          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(
              videoClips: recalculateTimelinePositions(remaining),
            ),
          );

          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              ref.invalidate(editorProjectProvider(projectId));
              ref.read(trimPreviewProvider(clipId).notifier).state = null;
              final newLength = remaining.length;
              if (newLength > 0) {
                ref.read(selectedClipIndexProvider(projectId).notifier).state =
                    ref
                        .read(selectedClipIndexProvider(projectId))
                        .clamp(0, newLength - 1);
              }
              return true;
            case Failure(:final message, :final code):
              state = AsyncError(
                FailureException(message: message, code: code),
                StackTrace.current,
              );
              return false;
          }
      }
    });
  }

  /// Updates original video soundtrack mix (volume / mute / denoise / enhance / duck).
  Future<bool> updateOriginalAudio({
    required String projectId,
    double? volume,
    bool? muted,
    bool? denoise,
    bool? voiceEnhance,
    bool? autoDuckMusic,
    String? voiceEffect,
    double? pitchSemitones,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final raw = volume ?? data.originalAudioVolume;
          final nextVolume = (raw.isNaN || raw.isInfinite)
              ? data.originalAudioVolume
              : raw.clamp(0.0, 1.0);
          final nextEnhance =
              voiceEnhance ?? data.originalAudioVoiceEnhance;
          // Voice Enhance supersedes basic denoise — clear denoise when
          // enhance turns on so the UI toggle state matches the bake path.
          final nextDenoise = nextEnhance
              ? false
              : (denoise ?? data.originalAudioDenoise);
          final updated = data.copyWith(
            originalAudioVolume: nextVolume,
            originalAudioMuted: muted ?? data.originalAudioMuted,
            originalAudioDenoise: nextDenoise,
            originalAudioVoiceEnhance: nextEnhance,
            autoDuckMusic: autoDuckMusic ?? data.autoDuckMusic,
            originalAudioVoiceEffect:
                voiceEffect ?? data.originalAudioVoiceEffect,
            originalAudioPitchSemitones:
                pitchSemitones ?? data.originalAudioPitchSemitones,
          );
          final saveResult = await _persistUnqueued(projectId, updated);
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Applies a Voice Effect preset to original audio (and optionally all tracks).
  Future<bool> applyVoiceEffect({
    required String projectId,
    required String voiceEffect,
    required double pitchSemitones,
    bool applyToAllClips = false,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final tracks = applyToAllClips
              ? [
                  for (final t in data.audioTracks)
                    t.copyWith(
                      voiceEffect: voiceEffect,
                      pitchSemitones: pitchSemitones,
                    ),
                ]
              : data.audioTracks;
          final updated = data.copyWith(
            originalAudioVoiceEffect: voiceEffect,
            originalAudioPitchSemitones: pitchSemitones,
            audioTracks: tracks,
          );
          final saveResult = await _persistUnqueued(projectId, updated);
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Imports music from the device into [projectId] (Audio → Music → Import).
  ///
  /// New clips are placed at [timelineStartMs] (playhead). Replace keeps the
  /// previous clip's timeline position and mix settings.
  Future<bool> importMusic({
    required String projectId,
    String? replaceTrackId,
    int timelineStartMs = 0,
  }) async {
    state = const AsyncLoading();

    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        project = data;
    }

    final startMs = clampAudioTimelineStartMs(timelineStartMs);
    final importResult = await ref
        .read(musicImportRepositoryProvider)
        .importMusicFromDevice(
          projectId: projectId,
          existingTracks: project.audioTracks,
          timelineStartMs: startMs,
        );

    switch (importResult) {
      case Failure(:final message, :final code):
        if (code == 'CANCELLED') {
          state = const AsyncData(null);
          return false;
        }
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        final tracks = _insertOrReplaceAudio(
          project.audioTracks,
          data,
          replaceTrackId: replaceTrackId,
          timelineStartMs: startMs,
        );
        final updated = project.copyWith(audioTracks: tracks);
        final saveResult =
            await _persist(projectId, updated);
        switch (saveResult) {
          case Success():
            state = const AsyncData(null);
            ref.invalidate(editorProjectProvider(projectId));
            final selectedId = replaceTrackId ?? tracks.last.id;
            ref.read(selectedAudioTrackIdProvider(projectId).notifier).state =
                selectedId;
            ref.read(audioLanesExpandedProvider.notifier).state = true;
            return true;
          case Failure(:final message, :final code):
            state = AsyncError(
              FailureException(message: message, code: code),
              StackTrace.current,
            );
            return false;
        }
    }
  }

  /// Adds a Featured catalog song as demo BGM on the timeline at the playhead.
  Future<bool> addFeaturedMusic({
    required String projectId,
    required String title,
    required int durationMs,
    String songId = 'featured',
    String? replaceTrackId,
    int timelineStartMs = 0,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        project = data;
    }

    final startMs = clampAudioTimelineStartMs(timelineStartMs);
    try {
      final track = await FeaturedMusicAudioFactory.createToneTrack(
        projectId: projectId,
        title: title,
        durationMs: durationMs,
        songId: songId,
        timelineStartMs: startMs,
      );
      final tracks = _insertOrReplaceAudio(
        project.audioTracks,
        track,
        replaceTrackId: replaceTrackId,
        timelineStartMs: startMs,
      );
      final updated = project.copyWith(audioTracks: tracks);
      final saveResult =
          await _persist(projectId, updated);
      switch (saveResult) {
        case Success():
          state = const AsyncData(null);
          ref.invalidate(editorProjectProvider(projectId));
          final selectedId = replaceTrackId ?? tracks.last.id;
          ref.read(selectedAudioTrackIdProvider(projectId).notifier).state =
              selectedId;
          ref.read(audioLanesExpandedProvider.notifier).state = true;
          return true;
        case Failure(:final message, :final code):
          state = AsyncError(
            FailureException(message: message, code: code),
            StackTrace.current,
          );
          return false;
      }
    } catch (_) {
      state = AsyncError(
        const FailureException(
          message: 'Could not add featured music.',
          code: 'IMPORT_FAILED',
        ),
        StackTrace.current,
      );
      return false;
    }
  }

  /// Saves a voice recording onto the timeline at [timelineStartMs] (playhead).
  Future<bool> addRecordedAudio({
    required String projectId,
    required String recordedPath,
    required int timelineStartMs,
    int? fallbackDurationMs,
  }) async {
    state = const AsyncLoading();
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        project = data;
    }

    final importResult =
        await ref.read(audioRecordRepositoryProvider).importRecordedFile(
              projectId: projectId,
              recordedPath: recordedPath,
              timelineStartMs: timelineStartMs,
              fallbackDurationMs: fallbackDurationMs,
            );
    switch (importResult) {
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        final tracks = [...project.audioTracks, data.copyWith(lane: 1)];
        final saveResult = await _persist(projectId, project.copyWith(audioTracks: tracks));
        switch (saveResult) {
          case Success():
            state = const AsyncData(null);
            ref.invalidate(editorProjectProvider(projectId));
            ref.read(selectedAudioTrackIdProvider(projectId).notifier).state =
                data.id;
            ref.read(audioLanesExpandedProvider.notifier).state = true;
            return true;
          case Failure(:final message, :final code):
            state = AsyncError(
              FailureException(message: message, code: code),
              StackTrace.current,
            );
            return false;
        }
    }
  }

  /// Adds a sound effect on the timeline at [timelineStartMs] (playhead).
  Future<bool> addSoundEffect({
    required String projectId,
    required String title,
    required int durationMs,
    required int timelineStartMs,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        project = data;
    }

    try {
      final generated = await FeaturedMusicAudioFactory.createToneTrack(
        projectId: projectId,
        title: title,
        durationMs: durationMs,
        songId: 'sfx_$title',
        timelineStartMs: clampAudioTimelineStartMs(timelineStartMs),
      );
      final endMs =
          durationMs.clamp(200, generated.sourceDurationMs).toInt();
      final track = generated.copyWith(
        trimEndMs: endMs,
        originalFileName: title,
      );
      final tracks = [...project.audioTracks, track];
      final saveResult = await _persist(projectId, project.copyWith(audioTracks: tracks));
      switch (saveResult) {
        case Success():
          state = const AsyncData(null);
          ref.invalidate(editorProjectProvider(projectId));
          ref.read(selectedAudioTrackIdProvider(projectId).notifier).state =
              track.id;
          return true;
        case Failure(:final message, :final code):
          state = AsyncError(
            FailureException(message: message, code: code),
            StackTrace.current,
          );
          return false;
      }
    } catch (_) {
      state = AsyncError(
        const FailureException(
          message: 'Could not add this effect.',
          code: 'IMPORT_FAILED',
        ),
        StackTrace.current,
      );
      return false;
    }
  }

  /// Extracts audio from [clipId] and places it on the timeline with the clip.
  Future<bool> extractAudioFromClip({
    required String projectId,
    required String clipId,
    void Function(double progress)? onProgress,
  }) async {
    state = const AsyncLoading();
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        project = data;
    }

    VideoClip? clip;
    for (final item in project.videoClips) {
      if (item.id == clipId) {
        clip = item;
        break;
      }
    }
    if (clip == null) {
      state = AsyncError(
        const FailureException(
          message: 'Select a video clip first.',
          code: 'NOT_FOUND',
        ),
        StackTrace.current,
      );
      return false;
    }

    final extractResult =
        await ref.read(audioExtractRepositoryProvider).extractFromClip(
              projectId: projectId,
              clip: clip,
              onProgress: onProgress,
            );
    switch (extractResult) {
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        final placed = data.copyWith(lane: 0);
        final tracks = [placed, ...project.audioTracks];
        final saveResult = await _persist(projectId, project.copyWith(
              audioTracks: tracks,
              originalAudioMuted: true,
            ));
        switch (saveResult) {
          case Success():
            state = const AsyncData(null);
            ref.invalidate(editorProjectProvider(projectId));
            ref.read(selectedAudioTrackIdProvider(projectId).notifier).state =
                placed.id;
            ref.read(highlightedAudioTrackIdProvider.notifier).state = placed.id;
            ref.read(audioLanesExpandedProvider.notifier).state = true;
            return true;
          case Failure(:final message, :final code):
            state = AsyncError(
              FailureException(message: message, code: code),
              StackTrace.current,
            );
            return false;
        }
    }
  }

  /// Moves an audio clip on the timeline without flashing import loading.
  Future<bool> moveAudioTrack({
    required String projectId,
    required String trackId,
    required int timelineStartMs,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.audioTracks.indexWhere((t) => t.id == trackId);
          if (index < 0) return false;
          final tracks = [...data.audioTracks];
          tracks[index] = tracks[index].copyWith(
            timelineStartMs: clampAudioTimelineStartMs(timelineStartMs),
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(audioTracks: tracks),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Updates volume / denoise / enhance / fade / speed / tone / loop on a track.
  Future<bool> updateAudioTrack({
    required String projectId,
    required String trackId,
    double? volume,
    bool? muted,
    bool? denoise,
    bool? voiceEnhance,
    int? fadeInMs,
    int? fadeOutMs,
    double? speed,
    double? pitchSemitones,
    double? bassBoost,
    double? midBoost,
    double? trebleBoost,
    bool? loudnessNormalize,
    bool? loop,
    String? voiceEffect,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.audioTracks.indexWhere((t) => t.id == trackId);
          if (index < 0) return false;
          final current = data.audioTracks[index];
          final nextVol = volume == null
              ? current.volume
              : (volume.isNaN || volume.isInfinite)
                  ? current.volume
                  : volume.clamp(0.0, 1.0);
          final visible = current.visibleDurationMs;
          final nextFadeIn = fadeInMs == null
              ? current.fadeInMs
              : fadeInMs.clamp(0, visible);
          final nextFadeOut = fadeOutMs == null
              ? current.fadeOutMs
              : fadeOutMs.clamp(0, visible);
          final nextEnhance = voiceEnhance ?? current.voiceEnhance;
          final nextDenoise =
              nextEnhance ? false : (denoise ?? current.denoise);
          final tracks = [...data.audioTracks];
          tracks[index] = current.copyWith(
            volume: nextVol,
            muted: muted,
            denoise: nextDenoise,
            voiceEnhance: nextEnhance,
            fadeInMs: nextFadeIn,
            fadeOutMs: nextFadeOut,
            speed: speed,
            pitchSemitones: pitchSemitones?.clamp(-12.0, 12.0).toDouble(),
            bassBoost: bassBoost?.clamp(0.0, 1.0).toDouble(),
            midBoost: midBoost?.clamp(0.0, 1.0).toDouble(),
            trebleBoost: trebleBoost?.clamp(0.0, 1.0).toDouble(),
            loudnessNormalize: loudnessNormalize,
            loop: loop,
            voiceEffect: voiceEffect,
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(audioTracks: tracks),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Removes an [AudioTrack] by [trackId].
  Future<bool> deleteAudioTrack({
    required String projectId,
    required String trackId,
  }) {
    return _enqueueEdit(projectId, () async {
      state = const AsyncLoading();

      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure(:final message, :final code):
          state = AsyncError(
            FailureException(message: message, code: code),
            StackTrace.current,
          );
          return false;
        case Success(:final data):
          final remaining =
              data.audioTracks.where((t) => t.id != trackId).toList();
          if (remaining.length == data.audioTracks.length) {
            state = AsyncError(
              const FailureException(
                message: 'Track not found.',
                code: 'NOT_FOUND',
              ),
              StackTrace.current,
            );
            return false;
          }
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(audioTracks: remaining),
          );
          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              ref.invalidate(editorProjectProvider(projectId));
              if (ref.read(selectedAudioTrackIdProvider(projectId)) ==
                  trackId) {
                ref
                    .read(selectedAudioTrackIdProvider(projectId).notifier)
                    .state = remaining.isEmpty ? null : remaining.first.id;
                if (remaining.isEmpty) {
                  ref.read(audioLanesExpandedProvider.notifier).state = false;
                }
              }
              return true;
            case Failure(:final message, :final code):
              state = AsyncError(
                FailureException(message: message, code: code),
                StackTrace.current,
              );
              return false;
          }
      }
    });
  }

  /// Saves trim in/out for an audio clip, keeping the right edge aligned.
  Future<bool> applyAudioTrim({
    required String projectId,
    required String trackId,
    required int trimStartMs,
    required int trimEndMs,
    required int timelineStartMs,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.audioTracks.indexWhere((t) => t.id == trackId);
          if (index < 0) return false;
          final track = data.audioTracks[index];
          final trimmed = clampAudioTrimRange(
            track: track,
            startMs: trimStartMs,
            endMs: trimEndMs,
          );
          final tracks = [...data.audioTracks];
          tracks[index] = track.copyWith(
            trimStartMs: trimmed.startMs,
            trimEndMs: trimmed.endMs,
            timelineStartMs: clampAudioTimelineStartMs(timelineStartMs),
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(audioTracks: tracks),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Splits the selected audio clip at the playhead.
  Future<bool> splitAudioTrack({
    required String projectId,
    required String trackId,
    required int playheadTimelineMs,
  }) {
    return _enqueueEdit(projectId, () async {
      state = const AsyncLoading();
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure(:final message, :final code):
          state = AsyncError(
            FailureException(message: message, code: code),
            StackTrace.current,
          );
          return false;
        case Success(:final data):
          final index = data.audioTracks.indexWhere((t) => t.id == trackId);
          if (index < 0) {
            state = const AsyncData(null);
            return false;
          }
          final split = splitAudioTrackAtPlayhead(
            track: data.audioTracks[index],
            playheadTimelineMs: playheadTimelineMs,
          );
          if (split == null) {
            state = const AsyncData(null);
            return false;
          }
          final tracks = [...data.audioTracks];
          tracks[index] = split.left;
          tracks.insert(index + 1, split.right);
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(audioTracks: tracks),
          );
          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              ref.invalidate(editorProjectProvider(projectId));
              ref.read(selectedAudioTrackIdProvider(projectId).notifier).state =
                  split.left.id;
              return true;
            case Failure(:final message, :final code):
              state = AsyncError(
                FailureException(message: message, code: code),
                StackTrace.current,
              );
              return false;
          }
      }
    });
  }

  /// Cuts out the middle source range and leaves two clips (InShot Precut → Cut).
  Future<bool> cutOutVideoClipRange({
    required String projectId,
    required String clipId,
    required int cutStartSourceMs,
    required int cutEndSourceMs,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clipId);
          if (index < 0) return false;
          final cut = cutOutMiddleOfClip(
            clip: data.videoClips[index],
            cutStartSourceMs: cutStartSourceMs,
            cutEndSourceMs: cutEndSourceMs,
          );
          if (cut == null) return false;
          var left = cut.left;
          var right = cut.right;
          if (left.reversed) {
            final cache = await bakeReversedClipPreview(
              projectId: projectId,
              clip: left,
            );
            left = cache == null
                ? left.copyWith(reversed: false, clearReversedCachePath: true)
                : left.copyWith(reversedCachePath: cache);
          }
          if (right.reversed) {
            final cache = await bakeReversedClipPreview(
              projectId: projectId,
              clip: right,
            );
            right = cache == null
                ? right.copyWith(reversed: false, clearReversedCachePath: true)
                : right.copyWith(reversedCachePath: cache);
          }
          final clips = [...data.videoClips];
          clips[index] = left;
          clips.insert(index + 1, right);
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: recalculateTimelinePositions(clips)),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              ref.read(selectedClipIndexProvider(projectId).notifier).state =
                  index;
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Replaces [clipId]'s media with a newly picked gallery video.
  Future<bool> replaceVideoClipSource({
    required String projectId,
    required String clipId,
    BuildContext? context,
  }) async {
    state = const AsyncLoading();
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        project = data;
    }

    final index = project.videoClips.indexWhere((c) => c.id == clipId);
    if (index < 0) {
      state = const AsyncData(null);
      return false;
    }
    final current = project.videoClips[index];

    final importResult = await ref
        .read(mediaImportRepositoryProvider)
        .importVideosFromGallery(
          projectId: projectId,
          existingClips: const [],
        );
    switch (importResult) {
      case Failure(:final message, :final code):
        if (code == 'CANCELLED') {
          state = const AsyncData(null);
          return false;
        }
        if (code == 'PERMISSION_PERMANENTLY_DENIED' &&
            context != null &&
            context.mounted) {
          final open = await showCustomDialog(
            context: context,
            title: 'Gallery access needed',
            message:
                'Video library permission is turned off. Open Settings to allow access.',
            confirmLabel: 'Open Settings',
            cancelLabel: 'Not now',
          );
          if (open == true) {
            await const PermissionService().openAppSettingsPage();
          }
        }
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        if (data.isEmpty) {
          state = const AsyncData(null);
          return false;
        }
        final picked = data.first;
        final replaced = current.copyWith(
          sourcePath: picked.sourcePath,
          sourceDurationMs: picked.sourceDurationMs,
          trimStartMs: 0,
          trimEndMs: picked.sourceDurationMs,
          thumbnailPath: picked.thumbnailPath,
          originalFileName: picked.originalFileName,
          clearReversedCachePath: true,
          clearSmoothSlowMoCachePath: true,
          clearPrivacyBlurCachePath: true,
          clearStabilizeCachePath: true,
          clearPersonCutoutCachePath: true,
          clearMagicEraseCachePath: true,
          reversed: false,
          stabilize: false,
          privacyBlur: false,
          personCutout: false,
          magicErase: false,
          smoothSlowMo: false,
        );
        final clips = [...project.videoClips];
        clips[index] = replaced;
        final saveResult = await _persist(
          projectId,
          project.copyWith(videoClips: recalculateTimelinePositions(clips)),
        );
        switch (saveResult) {
          case Success():
            state = const AsyncData(null);
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure(:final message, :final code):
            state = AsyncError(
              FailureException(message: message, code: code),
              StackTrace.current,
            );
            return false;
        }
    }
  }

  /// Splits the selected video clip at the playhead.
  Future<bool> splitVideoClip({
    required String projectId,
    required String clipId,
    required int playheadTimelineMs,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clipId);
          if (index < 0) return false;
          final split = splitVideoClipAtPlayhead(
            clip: data.videoClips[index],
            playheadTimelineMs: playheadTimelineMs,
          );
          if (split == null) return false;
          var left = split.left;
          var right = split.right;
          // Always drop stale reverse caches after a cut; rebake per new trim.
          if (left.reversed) {
            final cache = await bakeReversedClipPreview(
              projectId: projectId,
              clip: left,
            );
            if (cache == null) {
              left =
                  left.copyWith(reversed: false, clearReversedCachePath: true);
            } else {
              left = left.copyWith(reversedCachePath: cache);
            }
          }
          if (right.reversed) {
            final cache = await bakeReversedClipPreview(
              projectId: projectId,
              clip: right,
            );
            if (cache == null) {
              right = right.copyWith(
                reversed: false,
                clearReversedCachePath: true,
              );
            } else {
              right = right.copyWith(reversedCachePath: cache);
            }
          }
          final clips = [...data.videoClips];
          clips[index] = left;
          clips.insert(index + 1, right);
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: recalculateTimelinePositions(clips)),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              ref.read(selectedClipIndexProvider(projectId).notifier).state =
                  index + 1;
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Splits the clip at [playheadTimelineMs] and inserts a held-still freeze
  /// frame (default 2s) between the two halves — same cut math as
  /// [splitVideoClip], so the freeze lands on the exact frame under the
  /// playhead. Returns an error message on failure, or null on success.
  Future<String?> addFreezeFrame({
    required String projectId,
    required String clipId,
    required int playheadTimelineMs,
    int holdMs = 2000,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message):
        return message;
      case Success(:final data):
        project = data;
    }

    final index = project.videoClips.indexWhere((c) => c.id == clipId);
    if (index < 0) return 'Select a video clip first.';
    final clip = project.videoClips[index];
    if (clip.reversed) {
      return 'Turn off Reverse before adding a freeze frame.';
    }

    final split = splitVideoClipAtPlayhead(
      clip: clip,
      playheadTimelineMs: playheadTimelineMs,
    );
    if (split == null) {
      return 'Move the playhead over the clip to freeze.';
    }
    final left = split.left;
    final right = split.right;

    final bakedPath = await bakeFreezeFrame(
      projectId: projectId,
      sourcePath: clip.sourcePath,
      atMs: left.effectiveTrimEndMs,
      holdMs: holdMs,
    );
    if (bakedPath == null) {
      return 'Could not create the freeze frame.';
    }

    final freezeClip = VideoClip(
      id: VideoClip.newId(),
      sourcePath: bakedPath,
      sourceDurationMs: holdMs,
      trimStartMs: 0,
      trimEndMs: holdMs,
      originalFileName: 'Freeze frame',
    );

    final clips = [...project.videoClips];
    clips[index] = left;
    clips.insertAll(index + 1, [freezeClip, right]);

    final saveResult = await _persist(
      projectId,
      project.copyWith(videoClips: recalculateTimelinePositions(clips)),
    );
    switch (saveResult) {
      case Success():
        ref.invalidate(editorProjectProvider(projectId));
        ref.read(selectedClipIndexProvider(projectId).notifier).state =
            index + 1;
        return null;
      case Failure(:final message):
        return message;
    }
  }

  /// Toggles Privacy Blur on a video clip (bakes a static, face-detected —
  /// or center-fallback — blurred region into a cached file export reads
  /// from instead of the original).
  Future<bool> toggleVideoClipPrivacyBlur({
    required String projectId,
    required String clipId,
  }) async {
    try {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clipId);
          if (index < 0) return false;
          final current = data.videoClips[index];
          final enable = !current.privacyBlur;

          var cachePath = current.privacyBlurCachePath;
          if (enable) {
            final sampleAtMs = current.trimStartMs +
                (current.effectiveTrimEndMs - current.trimStartMs) ~/ 2;
            try {
              cachePath = await VideoPrivacyBlurProcessor.bake(
                sourcePath: current.sourcePath,
                sampleAtMs: sampleAtMs,
              );
            } catch (_) {
              return false;
            }
          }

          final clips = [...data.videoClips];
          clips[index] = current.copyWith(
            privacyBlur: enable,
            privacyBlurCachePath:
                enable ? cachePath : current.privacyBlurCachePath,
          );

          final saveResult = await _persist(
            projectId,
            data.copyWith(videoClips: clips),
          );
          switch (saveResult) {
            case Success():
              if (state.isLoading) {
                state = const AsyncData(null);
              }
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    } catch (_) {
      return false;
    }
  }

  /// Sets Stabilizer level on a clip (bakes vidstab/deshake when not Original).
  Future<bool> setVideoClipStabilizeLevel({
    required String projectId,
    required String clipId,
    required StabilizeLevel level,
  }) async {
    try {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clipId);
          if (index < 0) return false;
          final current = data.videoClips[index];
          final currentLevel =
              StabilizeLevelX.fromName(current.stabilizeLevel);
          final already =
              (!level.isOn && !current.stabilize) ||
              (level.isOn &&
                  current.stabilize &&
                  currentLevel == level &&
                  current.hasActiveStabilize);
          if (already) return true;

          String? cachePath = current.stabilizeCachePath;
          if (level.isOn) {
            cachePath = await bakeStabilizeClip(
              projectId: projectId,
              clip: current,
              level: level,
            );
            if (cachePath == null) return false;
          }

          final clips = [...data.videoClips];
          clips[index] = current.copyWith(
            stabilize: level.isOn,
            stabilizeLevel: level.name,
            stabilizeCachePath: level.isOn ? cachePath : null,
            clearStabilizeCachePath: !level.isOn,
          );

          final saveResult = await _persist(
            projectId,
            data.copyWith(videoClips: clips),
          );
          switch (saveResult) {
            case Success():
              if (state.isLoading) {
                state = const AsyncData(null);
              }
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    } catch (_) {
      return false;
    }
  }

  /// Toggles Video Stabilize on/off (keeps last non-Original level).
  Future<bool> toggleVideoClipStabilize({
    required String projectId,
    required String clipId,
  }) async {
    try {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clipId);
          if (index < 0) return false;
          final current = data.videoClips[index];
          if (current.stabilize) {
            return setVideoClipStabilizeLevel(
              projectId: projectId,
              clipId: clipId,
              level: StabilizeLevel.original,
            );
          }
          final saved = StabilizeLevelX.fromName(current.stabilizeLevel);
          return setVideoClipStabilizeLevel(
            projectId: projectId,
            clipId: clipId,
            level: saved.isOn ? saved : StabilizeLevel.standard,
          );
      }
    } catch (_) {
      return false;
    }
  }

  /// Toggles reverse playback on a video clip (bakes a smooth preview cache).
  Future<bool> toggleVideoClipReverse({
    required String projectId,
    required String clipId,
  }) async {
    try {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clipId);
          if (index < 0) return false;
          final current = data.videoClips[index];
          final enable = !current.reversed;

          var cachePath = current.reversedCachePath;
          if (enable) {
            cachePath = await bakeReversedClipPreview(
              projectId: projectId,
              clip: current,
            );
            if (cachePath == null ||
                cachePath.trim().isEmpty ||
                !File(cachePath).existsSync() ||
                File(cachePath).lengthSync() <= 0) {
              return false;
            }
          }

          final clips = [...data.videoClips];
          clips[index] = current.copyWith(
            reversed: enable,
            reversedCachePath: enable ? cachePath : current.reversedCachePath,
          );

          final saveResult =
              await _persist(projectId, 
                    data.copyWith(videoClips: clips),
                  );
          switch (saveResult) {
            case Success():
              // Never leave a prior AsyncLoading from another action hanging.
              if (state.isLoading) {
                state = const AsyncData(null);
              }
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    } catch (_) {
      return false;
    }
  }

  /// "Auto Reframe": detects the largest face in the clip (one
  /// representative frame at its visual midpoint) and sets
  /// [VideoClip.cropOffsetX] so the clip's EXISTING crop-aspect-ratio pan
  /// (already a manual feature — Crop tool's aspect + zoom + offset)
  /// centers on it instead of the frame's geometric middle. Requires the
  /// clip to already have a crop aspect ratio chosen (e.g. 9:16) — this
  /// only aims the existing pan, it doesn't pick an aspect itself. Bumps
  /// zoom up a bit from the default (if still at 0) so there's meaningful
  /// panning room; leaves a manually-chosen zoom alone.
  Future<({bool success, String? errorMessage})> autoReframeClip({
    required String projectId,
    required String clipId,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message):
        return (success: false, errorMessage: message);
      case Success(:final data):
        project = data;
    }

    final index = project.videoClips.indexWhere((c) => c.id == clipId);
    if (index < 0) {
      return (success: false, errorMessage: 'Select a video clip first.');
    }
    final clip = project.videoClips[index];
    final aspectRatio = clipCropExportSpec(clip).aspectRatio;
    if (aspectRatio == null) {
      return (
        success: false,
        errorMessage: 'Pick a crop ratio (e.g. 9:16) first, then Auto Reframe.',
      );
    }

    final span = clip.effectiveTrimEndMs - clip.trimStartMs;
    final sampleMs = <int>[
      clip.trimStartMs + (span * 0.25).round(),
      clip.trimStartMs + span ~/ 2,
      clip.trimStartMs + (span * 0.75).round(),
    ];
    final faces = <ReframeFaceResult>[];
    for (final at in sampleMs) {
      try {
        faces.add(
          await ReframeFaceProcessor.detectFace(
            sourcePath: clip.sourcePath,
            sampleAtMs: at.clamp(clip.trimStartMs, clip.effectiveTrimEndMs - 1),
          ),
        );
      } on NoFaceDetectedException {
        // Try next sample.
      }
    }
    if (faces.isEmpty) {
      return (
        success: false,
        errorMessage: 'No face detected in this clip.',
      );
    }
    final faceCenterX =
        faces.map((f) => f.faceCenterX).reduce((a, b) => a + b) / faces.length;
    final faceCenterY =
        faces.map((f) => f.faceCenterY).reduce((a, b) => a + b) / faces.length;
    final face = faces.first;

    final nextZoomSteps = clip.cropZoom == 0 ? 35 : clip.cropZoom;
    final nextZoom = 1.0 + (nextZoomSteps / 50.0) * 0.45;
    final offsetX = computeAutoReframeOffsetX(
      faceCenterXPx: faceCenterX,
      originalWidth: face.frameWidth.toDouble(),
      originalHeight: face.frameHeight.toDouble(),
      aspectRatio: aspectRatio,
      zoom: nextZoom,
    );
    final offsetY = computeAutoReframeOffsetY(
      faceCenterYPx: faceCenterY,
      originalWidth: face.frameWidth.toDouble(),
      originalHeight: face.frameHeight.toDouble(),
      aspectRatio: aspectRatio,
      zoom: nextZoom,
    );

    final clips = [...project.videoClips];
    clips[index] = clip.copyWith(
      cropZoom: nextZoomSteps,
      cropOffsetX: offsetX,
      cropOffsetY: offsetY,
    );

    final saveResult = await _persist(
      projectId,
      project.copyWith(videoClips: clips),
    );
    switch (saveResult) {
      case Failure(:final message):
        return (success: false, errorMessage: message);
      case Success():
        ref.invalidate(editorProjectProvider(projectId));
        return (success: true, errorMessage: null);
    }
  }

  /// Updates clip orientation: 90° rotate and/or horizontal flip.
  Future<bool> updateVideoClipOrientation({
    required String projectId,
    required String clipId,
    int? rotation,
    bool? flipHorizontal,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clipId);
          if (index < 0) return false;
          final current = data.videoClips[index];
          final nextRotation = rotation == null
              ? current.rotation
              : ((rotation % 360) + 360) % 360;
          final clips = [...data.videoClips];
          clips[index] = current.copyWith(
            rotation: nextRotation,
            flipHorizontal: flipHorizontal,
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: clips),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Updates playback speed / curve / Smooth Slow-Mo on a video clip and
  /// reflows the timeline. When Smooth Slow-Mo is active (`speed < 1.0`),
  /// kicks off a background 60fps optical-flow cache bake for smooth preview.
  Future<bool> updateVideoClipSpeed({
    required String projectId,
    required String clipId,
    double? speed,
    String? speedCurve,
    double? speedCurveMid,
    bool? smoothSlowMo,
  }) async {
    VideoClip? clipToBake;
    final ok = await _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clipId);
          if (index < 0) return false;
          final current = data.videoClips[index];
          final nextSpeed = speed == null
              ? current.speed
              : (speed.isNaN || speed.isInfinite
                  ? current.speed
                  : speed.clamp(0.25, 4.0));
          final nextSmooth = smoothSlowMo ?? current.smoothSlowMo;
          final updatedClip = current.copyWith(
            speed: nextSpeed,
            speedCurve: speedCurve,
            speedCurveMid: speedCurveMid,
            smoothSlowMo: nextSmooth,
            clearSmoothSlowMoCachePath: !nextSmooth || nextSpeed >= 0.99,
          );
          final clips = [...data.videoClips];
          clips[index] = updatedClip;
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: recalculateTimelinePositions(clips)),
          );
          switch (saveResult) {
            case Success():
              if (updatedClip.hasActiveSmoothSlowMo &&
                  !updatedClip.playsSmoothSlowMoBake) {
                clipToBake = updatedClip;
              }
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
    if (ok && clipToBake != null) {
      unawaited(
        _bakeSmoothSlowMoCache(projectId: projectId, clip: clipToBake!),
      );
    }
    return ok;
  }

  Future<void> _bakeSmoothSlowMoCache({
    required String projectId,
    required VideoClip clip,
  }) async {
    final cachePath = await bakeSmoothSlowMoPreview(
      projectId: projectId,
      clip: clip,
    );
    if (cachePath == null) return;
    await _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clip.id);
          if (index < 0) return false;
          final latest = data.videoClips[index];
          if (!latest.hasActiveSmoothSlowMo ||
              latest.trimStartMs != clip.trimStartMs ||
              latest.effectiveTrimEndMs != clip.effectiveTrimEndMs) {
            return false;
          }
          final clips = [...data.videoClips];
          clips[index] = latest.copyWith(smoothSlowMoCachePath: cachePath);
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: clips),
            recordHistory: false,
          );
          if (saveResult is Success) {
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          }
          return false;
      }
    });
  }

  /// Toggles a clip between main lane (`0`) and B-roll overlay (`1`).
  Future<bool> toggleClipBrollLane({
    required String projectId,
    required String clipId,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clipId);
          if (index < 0) return false;
          final current = data.videoClips[index];
          if (!current.isBroll) {
            final mainCount = data.videoClips.where((c) => !c.isBroll).length;
            if (mainCount <= 1) {
              // Keep at least one main-lane clip for the primary timeline.
              return false;
            }
          }
          final clips = [...data.videoClips];
          clips[index] = current.copyWith(
            lane: current.isBroll ? 0 : 1,
            // Fresh B-roll starts as a corner PIP-sized overlay.
            overlayX: current.isBroll ? current.overlayX : 0.55,
            overlayY: current.isBroll ? current.overlayY : 0.55,
            overlayScale: current.isBroll ? current.overlayScale : 1.0,
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: recalculateTimelinePositions(clips)),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Updates static [VideoClip.opacity] (used when no keyframes / live draft).
  Future<bool> updateClipOpacity({
    required String projectId,
    required String clipId,
    required double opacity,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clipId);
          if (index < 0) return false;
          final clips = [...data.videoClips];
          clips[index] = data.videoClips[index].copyWith(
            opacity: opacity.clamp(0.0, 1.0),
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: clips),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Sets the shape mask on a video clip (`none`, `circle`, `heart`, …).
  Future<bool> updateClipMaskShape({
    required String projectId,
    required String clipId,
    required String maskShape,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clipId);
          if (index < 0) return false;
          final clips = [...data.videoClips];
          clips[index] = data.videoClips[index].copyWith(
            maskShape: maskShape,
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: clips),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Adds / replaces a transform keyframe at [localMs] within the clip.
  Future<bool> addClipKeyframe({
    required String projectId,
    required String clipId,
    required int localMs,
    double? opacity,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clipId);
          if (index < 0) return false;
          final current = data.videoClips[index];
          final t = localMs.clamp(0, current.visibleDurationMs);
          final sample = current.transformAt(t);
          final nextKey = ClipTransformKeyframe(
            timeMs: t,
            x: sample.x,
            y: sample.y,
            scale: sample.scale,
            rotationDeg: sample.rotationDeg,
            opacity: (opacity ?? sample.opacity).clamp(0.0, 1.0),
          );
          final keys = [
            for (final k in current.keyframes)
              if (k.timeMs != t) k,
            nextKey,
          ]..sort((a, b) => a.timeMs.compareTo(b.timeMs));
          final clips = [...data.videoClips];
          clips[index] = current.copyWith(keyframes: keys);
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: clips),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Adds a chapter marker on [clipId] at [localMs] (relative to clip start).
  Future<bool> addClipMarker({
    required String projectId,
    required String clipId,
    required int localMs,
    String label = 'Mark',
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clipId);
          if (index < 0) return false;
          final current = data.videoClips[index];
          final t = localMs.clamp(0, current.visibleDurationMs);
          final markers = [
            ...current.markers.where((m) => m.timeMs != t),
            ClipMarker(
              id: 'm_${DateTime.now().microsecondsSinceEpoch}',
              timeMs: t,
              label: label,
            ),
          ]..sort((a, b) => a.timeMs.compareTo(b.timeMs));
          final clips = [...data.videoClips];
          clips[index] = current.copyWith(markers: markers);
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: clips),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Persists filter / effect look without blocking the preview.
  Future<bool> updatePreviewLook({
    required String projectId,
    required PreviewLook look,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(look: look),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Persists per-clip filter + color adjustments (autosave / confirm).
  Future<bool> updateClipFilterState({
    required String projectId,
    required String clipId,
    required ClipFilterState filter,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index =
              data.videoClips.indexWhere((clip) => clip.id == clipId);
          if (index < 0) return false;
          final clips = [...data.videoClips];
          clips[index] = clips[index].copyWith(filter: filter);
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: clips),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Applies Auto Color Grade (frame sample or named preset) to [clipId].
  Future<ClipFilterState?> autoColorGradeClip({
    required String projectId,
    required String clipId,
    AutoColorGradePreset preset = AutoColorGradePreset.auto,
  }) async {
    try {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return null;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clipId);
          if (index < 0) return null;
          final clip = data.videoClips[index];
          final grade = await resolveAutoColorGrade(
            clip: clip,
            preset: preset,
          );
          final clips = [...data.videoClips];
          clips[index] = clip.copyWith(filter: grade);
          final saveResult = await _persist(
            projectId,
            data.copyWith(videoClips: clips),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return grade;
            case Failure():
              return null;
          }
      }
    } catch (_) {
      return null;
    }
  }

  /// Copies color grade from [sourceClipId] onto [targetClipId] (Match Color).
  Future<bool> matchClipColor({
    required String projectId,
    required String targetClipId,
    required String sourceClipId,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final matched = match_color.matchClipColor(
            clips: data.videoClips,
            targetClipId: targetClipId,
            sourceClipId: sourceClipId,
          );
          if (matched == null) return false;
          final clips = [
            for (final clip in data.videoClips)
              if (clip.id == targetClipId) matched else clip,
          ];
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: clips),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Attaches / clears clip-follow motion tracking for a text layer.
  Future<bool> setTextLayerMotionTrack({
    required String projectId,
    required String layerId,
    String? trackClipId,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.textLayers.indexWhere((l) => l.id == layerId);
          if (index < 0) return false;
          final layers = [...data.textLayers];
          final clear = trackClipId == null || trackClipId.trim().isEmpty;
          layers[index] = layers[index].copyWith(
            trackClipId: clear ? null : trackClipId.trim(),
            clearTrackClipId: clear,
            clearMotionTrackTarget: clear,
            clearMotionTrackPoints: clear,
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(textLayers: layers),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Attaches / clears clip-follow motion tracking for a sticker layer.
  Future<bool> setStickerLayerMotionTrack({
    required String projectId,
    required String layerId,
    String? trackClipId,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.stickerLayers.indexWhere((l) => l.id == layerId);
          if (index < 0) return false;
          final layers = [...data.stickerLayers];
          final clear = trackClipId == null || trackClipId.trim().isEmpty;
          layers[index] = layers[index].copyWith(
            trackClipId: clear ? null : trackClipId.trim(),
            clearTrackClipId: clear,
            clearMotionTrackTarget: clear,
            clearMotionTrackPoints: clear,
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(stickerLayers: layers),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Bakes ML Kit pose samples (hand/body/face) onto a text layer.
  Future<({bool success, String? errorMessage})> bakeTextLayerPoseTrack({
    required String projectId,
    required String layerId,
    required String target,
    String? trackClipId,
  }) async {
    if (!MotionTrackTargets.isValid(target)) {
      return (success: false, errorMessage: 'Pick Hand, Body, or Face.');
    }
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message):
        return (success: false, errorMessage: message);
      case Success(:final data):
        project = data;
    }
    final layerIndex = project.textLayers.indexWhere((l) => l.id == layerId);
    if (layerIndex < 0) {
      return (success: false, errorMessage: 'Select a text layer first.');
    }
    final layer = project.textLayers[layerIndex];
    final clip = _clipForLayerTrack(
      clips: project.videoClips,
      preferredClipId: trackClipId ?? layer.trackClipId,
      layerStartMs: layer.timelineStartMs,
      layerEndMs: layer.timelineEndMs,
    );
    if (clip == null) {
      return (success: false, errorMessage: 'Add a video clip to track.');
    }

    try {
      final points = await VideoPoseTrackProcessor.bakeTrack(
        sourcePath: clip.sourcePath,
        target: target,
        trimStartMs: clip.trimStartMs,
        trimEndMs: clip.effectiveTrimEndMs,
        timelineStartMs: clip.timelineStartMs,
      );
      final ok = await _enqueueEdit(projectId, () async {
        final latest = await ref
            .read(projectRepositoryProvider)
            .getProject(projectId);
        switch (latest) {
          case Failure():
            return false;
          case Success(:final data):
            final i = data.textLayers.indexWhere((l) => l.id == layerId);
            if (i < 0) return false;
            final layers = [...data.textLayers];
            layers[i] = layers[i].copyWith(
              trackClipId: clip.id,
              motionTrackTarget: target,
              motionTrackPoints: points,
            );
            final save = await _persistUnqueued(
              projectId,
              data.copyWith(textLayers: layers),
            );
            switch (save) {
              case Success():
                ref.invalidate(editorProjectProvider(projectId));
                return true;
              case Failure():
                return false;
            }
        }
      });
      if (!ok) {
        return (success: false, errorMessage: 'Could not save motion track.');
      }
      return (success: true, errorMessage: null);
    } on NoPoseTrackException catch (e) {
      return (success: false, errorMessage: e.message);
    } catch (_) {
      return (success: false, errorMessage: 'Motion track failed.');
    }
  }

  /// Bakes ML Kit pose samples (hand/body/face) onto a sticker layer.
  Future<({bool success, String? errorMessage})> bakeStickerLayerPoseTrack({
    required String projectId,
    required String layerId,
    required String target,
    String? trackClipId,
  }) async {
    if (!MotionTrackTargets.isValid(target)) {
      return (success: false, errorMessage: 'Pick Hand, Body, or Face.');
    }
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message):
        return (success: false, errorMessage: message);
      case Success(:final data):
        project = data;
    }
    final layerIndex =
        project.stickerLayers.indexWhere((l) => l.id == layerId);
    if (layerIndex < 0) {
      return (success: false, errorMessage: 'Select a sticker first.');
    }
    final layer = project.stickerLayers[layerIndex];
    final clip = _clipForLayerTrack(
      clips: project.videoClips,
      preferredClipId: trackClipId ?? layer.trackClipId,
      layerStartMs: layer.timelineStartMs,
      layerEndMs: layer.timelineEndMs,
    );
    if (clip == null) {
      return (success: false, errorMessage: 'Add a video clip to track.');
    }

    try {
      final points = await VideoPoseTrackProcessor.bakeTrack(
        sourcePath: clip.sourcePath,
        target: target,
        trimStartMs: clip.trimStartMs,
        trimEndMs: clip.effectiveTrimEndMs,
        timelineStartMs: clip.timelineStartMs,
      );
      final ok = await _enqueueEdit(projectId, () async {
        final latest = await ref
            .read(projectRepositoryProvider)
            .getProject(projectId);
        switch (latest) {
          case Failure():
            return false;
          case Success(:final data):
            final i = data.stickerLayers.indexWhere((l) => l.id == layerId);
            if (i < 0) return false;
            final layers = [...data.stickerLayers];
            layers[i] = layers[i].copyWith(
              trackClipId: clip.id,
              motionTrackTarget: target,
              motionTrackPoints: points,
            );
            final save = await _persistUnqueued(
              projectId,
              data.copyWith(stickerLayers: layers),
            );
            switch (save) {
              case Success():
                ref.invalidate(editorProjectProvider(projectId));
                return true;
              case Failure():
                return false;
            }
        }
      });
      if (!ok) {
        return (success: false, errorMessage: 'Could not save motion track.');
      }
      return (success: true, errorMessage: null);
    } on NoPoseTrackException catch (e) {
      return (success: false, errorMessage: e.message);
    } catch (_) {
      return (success: false, errorMessage: 'Motion track failed.');
    }
  }

  VideoClip? _clipForLayerTrack({
    required List<VideoClip> clips,
    required String? preferredClipId,
    required int layerStartMs,
    required int layerEndMs,
  }) {
    if (clips.isEmpty) return null;
    final preferred = preferredClipId?.trim();
    if (preferred != null && preferred.isNotEmpty) {
      for (final c in clips) {
        if (c.id == preferred) return c;
      }
    }
    for (final c in clips) {
      final end = c.timelineStartMs + c.visibleDurationMs;
      if (layerEndMs > c.timelineStartMs && layerStartMs < end) return c;
    }
    return clips.first;
  }

  /// Persists a clip's chroma key (background removal) settings.
  Future<bool> updateClipChromaKey({
    required String projectId,
    required String clipId,
    required ChromaKeyState chromaKey,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index =
              data.videoClips.indexWhere((clip) => clip.id == clipId);
          if (index < 0) return false;
          final clips = [...data.videoClips];
          clips[index] = clips[index].copyWith(chromaKey: chromaKey);
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: clips),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Persists per-clip green ↔ magenta tint.
  Future<bool> updateClipTint({
    required String projectId,
    required String clipId,
    required double tint,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index =
              data.videoClips.indexWhere((clip) => clip.id == clipId);
          if (index < 0) return false;
          final clips = [...data.videoClips];
          final current = clips[index];
          clips[index] = current.copyWith(
            filter: current.filter.copyWith(tint: tint.clamp(-1.0, 1.0)),
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: clips),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Duplicates an audio clip immediately after the original.
  Future<bool> duplicateAudioTrack({
    required String projectId,
    required String trackId,
  }) {
    return _enqueueEdit(projectId, () async {
      state = const AsyncLoading();
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure(:final message, :final code):
          state = AsyncError(
            FailureException(message: message, code: code),
            StackTrace.current,
          );
          return false;
        case Success(:final data):
          final index = data.audioTracks.indexWhere((t) => t.id == trackId);
          if (index < 0) {
            state = const AsyncData(null);
            return false;
          }
          final track = data.audioTracks[index];
          final copy = track.copyWith(
            id: AudioTrack.newId(),
            timelineStartMs: track.timelineStartMs + track.visibleDurationMs,
          );
          final tracks = [...data.audioTracks]..insert(index + 1, copy);
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(audioTracks: tracks),
          );
          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              ref.invalidate(editorProjectProvider(projectId));
              ref.read(selectedAudioTrackIdProvider(projectId).notifier).state =
                  copy.id;
              return true;
            case Failure(:final message, :final code):
              state = AsyncError(
                FailureException(message: message, code: code),
                StackTrace.current,
              );
              return false;
          }
      }
    });
  }

  List<AudioTrack> _insertOrReplaceAudio(
    List<AudioTrack> existing,
    AudioTrack incoming, {
    String? replaceTrackId,
    int? timelineStartMs,
  }) {
    final startMs = clampAudioTimelineStartMs(
      timelineStartMs ?? incoming.timelineStartMs,
    );
    if (replaceTrackId == null) {
      return [
        ...existing,
        incoming.copyWith(timelineStartMs: startMs),
      ];
    }
    final index = existing.indexWhere((t) => t.id == replaceTrackId);
    if (index < 0) {
      return [
        ...existing,
        incoming.copyWith(timelineStartMs: startMs),
      ];
    }
    final previous = existing[index];
    final merged = incoming.copyWith(
      id: previous.id,
      timelineStartMs: previous.timelineStartMs,
      volume: previous.volume,
      muted: previous.muted,
      fadeInMs: previous.fadeInMs,
      fadeOutMs: previous.fadeOutMs,
      speed: previous.speed,
      denoise: previous.denoise,
      voiceEnhance: previous.voiceEnhance,
      pitchSemitones: previous.pitchSemitones,
      bassBoost: previous.bassBoost,
      midBoost: previous.midBoost,
      trebleBoost: previous.trebleBoost,
      loudnessNormalize: previous.loudnessNormalize,
      voiceEffect: previous.voiceEffect,
      loop: previous.loop,
      lane: previous.lane,
    );
    final next = [...existing];
    next[index] = merged;
    return next;
  }

  /// Lays script / topic lines onto the timeline as text + first-clip markers.
  Future<({int beatCount, String? errorMessage})> applyScriptToTimeline({
    required String projectId,
    required String script,
  }) {
    return _enqueueEdit(projectId, () async {
      state = const AsyncLoading();
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure(:final message):
          state = const AsyncData(null);
          return (beatCount: 0, errorMessage: message);
        case Success(:final data):
          final beats = scriptBeatsFromText(
            script: script,
            timelineDurationMs: data.timelineDurationMs,
          );
          if (beats.isEmpty) {
            state = const AsyncData(null);
            return (beatCount: 0, errorMessage: 'Script is empty.');
          }
          final layers = textLayersFromScriptBeats(beats);
          var stack = data.resolvedOverlayStack;
          for (final layer in layers) {
            stack = pushOverlayToFront(stack, layer.id);
          }
          var clips = [...data.videoClips];
          if (clips.isNotEmpty) {
            final host = clips.first;
            final markers = markersFromScriptBeats(
              beats,
              clipTimelineStartMs: host.timelineStartMs,
            );
            clips[0] = host.copyWith(
              markers: [...host.markers, ...markers],
            );
          }
          final updated = data.copyWith(
            textLayers: [...data.textLayers, ...layers],
            overlayStack: stack,
            videoClips: clips,
          );
          final saveResult = await _persistUnqueued(projectId, updated);
          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              ref.invalidate(editorProjectProvider(projectId));
              return (beatCount: beats.length, errorMessage: null);
            case Failure(:final message):
              state = const AsyncData(null);
              return (beatCount: 0, errorMessage: message);
          }
      }
    });
  }

  /// Re-runs a viral template as a "regenerate variant" pass.
  Future<({bool ok, String summary, String? errorMessage})>
      regenerateEditVariant({
    required String projectId,
    ViralEditTemplate? template,
  }) {
    final pack = template ??
        kViralEditTemplates[
            DateTime.now().millisecond % kViralEditTemplates.length];
    return applyViralTemplate(projectId: projectId, template: pack);
  }

  /// Links the selected clip as a nested sequence of [nestedProjectId].
  Future<bool> nestClipSequence({
    required String projectId,
    required String clipId,
    required String nestedProjectId,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.videoClips.indexWhere((c) => c.id == clipId);
          if (index < 0) return false;
          final clips = [...data.videoClips];
          clips[index] = asNestedSequenceClip(
            clip: clips[index],
            nestedProjectId: nestedProjectId,
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: clips),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Toggles ML person BG remove: bakes selfie-seg frames → cutout MP4.
  Future<({bool success, String? errorMessage})> setPersonCutout({
    required String projectId,
    required String clipId,
    required bool enabled,
  }) async {
    try {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      late final EditorProject project;
      switch (projectResult) {
        case Failure(:final message):
          return (success: false, errorMessage: message);
        case Success(:final data):
          project = data;
      }
      final index = project.videoClips.indexWhere((c) => c.id == clipId);
      if (index < 0) {
        return (success: false, errorMessage: 'Select a video clip first.');
      }
      final current = project.videoClips[index];

      String? cachePath = current.personCutoutCachePath;
      var chroma = current.chromaKey;
      if (enabled) {
        final existing = cachePath?.trim();
        if (existing == null ||
            existing.isEmpty ||
            !File(existing).existsSync()) {
          final baked = await VideoPersonCutoutProcessor.bake(
            sourcePath: current.sourcePath,
            trimStartMs: current.trimStartMs,
            trimEndMs: current.effectiveTrimEndMs,
          );
          cachePath = baked.cachePath;
          chroma = baked.chromaKey;
        } else {
          chroma = const ChromaKeyState(
            enabled: true,
            keyColor: kGreenScreenColor,
            similarity: 0.32,
            blend: 0.16,
            fill: ChromaFill.color,
            fillColor: 0xFF101010,
          );
        }
      } else {
        chroma = current.chromaKey.copyWith(enabled: false);
      }

      final clips = [...project.videoClips];
      clips[index] = current.copyWith(
        personCutout: enabled,
        personCutoutCachePath:
            enabled ? cachePath : current.personCutoutCachePath,
        clearPersonCutoutCachePath: !enabled,
        chromaKey: chroma,
      );
      final saveResult = await _persist(
        projectId,
        project.copyWith(videoClips: clips),
      );
      switch (saveResult) {
        case Success():
          ref.invalidate(editorProjectProvider(projectId));
          return (success: true, errorMessage: null);
        case Failure(:final message):
          return (success: false, errorMessage: message);
      }
    } on PersonCutoutBakeException catch (e) {
      return (success: false, errorMessage: e.message);
    } catch (_) {
      return (success: false, errorMessage: 'Person BG bake failed.');
    }
  }

  /// Turns magic erase off (keeps cache for re-apply).
  Future<({bool success, String? errorMessage})> clearMagicErase({
    required String projectId,
    required String clipId,
  }) async {
    return _setMagicEraseFlag(
      projectId: projectId,
      clipId: clipId,
      enabled: false,
    );
  }

  /// Re-enables an existing magic-erase bake without re-brushing.
  Future<({bool success, String? errorMessage})> reenableMagicErase({
    required String projectId,
    required String clipId,
  }) async {
    return _setMagicEraseFlag(
      projectId: projectId,
      clipId: clipId,
      enabled: true,
    );
  }

  Future<({bool success, String? errorMessage})> _setMagicEraseFlag({
    required String projectId,
    required String clipId,
    required bool enabled,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message):
        return (success: false, errorMessage: message);
      case Success(:final data):
        project = data;
    }
    final index = project.videoClips.indexWhere((c) => c.id == clipId);
    if (index < 0) {
      return (success: false, errorMessage: 'Select a video clip first.');
    }
    final current = project.videoClips[index];
    if (enabled) {
      final cache = current.magicEraseCachePath?.trim();
      if (cache == null || cache.isEmpty || !File(cache).existsSync()) {
        return (
          success: false,
          errorMessage: 'Paint a region to erase first.',
        );
      }
    }
    final clips = [...project.videoClips];
    clips[index] = current.copyWith(
      magicErase: enabled,
      clearMagicEraseCachePath: !enabled,
    );
    final saveResult = await _persist(
      projectId,
      project.copyWith(videoClips: clips),
    );
    switch (saveResult) {
      case Success():
        ref.invalidate(editorProjectProvider(projectId));
        return (success: true, errorMessage: null);
      case Failure(:final message):
        return (success: false, errorMessage: message);
    }
  }

  /// Bakes brush heal into a cached video and enables magic erase.
  Future<({bool success, String? errorMessage})> bakeMagicErase({
    required String projectId,
    required String clipId,
    required List<DoodleStroke> strokes,
  }) async {
    try {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      late final EditorProject project;
      switch (projectResult) {
        case Failure(:final message):
          return (success: false, errorMessage: message);
        case Success(:final data):
          project = data;
      }
      final index = project.videoClips.indexWhere((c) => c.id == clipId);
      if (index < 0) {
        return (success: false, errorMessage: 'Select a video clip first.');
      }
      final current = project.videoClips[index];
      final cachePath = await VideoMagicEraseProcessor.bake(
        sourcePath: current.sourcePath,
        trimStartMs: current.trimStartMs,
        trimEndMs: current.effectiveTrimEndMs,
        strokes: strokes,
      );
      final clips = [...project.videoClips];
      clips[index] = current.copyWith(
        magicErase: true,
        magicEraseCachePath: cachePath,
      );
      final saveResult = await _persist(
        projectId,
        project.copyWith(videoClips: clips),
      );
      switch (saveResult) {
        case Success():
          ref.invalidate(editorProjectProvider(projectId));
          return (success: true, errorMessage: null);
        case Failure(:final message):
          return (success: false, errorMessage: message);
      }
    } on MagicEraseBakeException catch (e) {
      return (success: false, errorMessage: e.message);
    } catch (_) {
      return (success: false, errorMessage: 'Magic Erase bake failed.');
    }
  }

  /// Runs a viral / AutoCut [template] (cut / highlights / intro / outro).
  Future<({bool ok, String summary, String? errorMessage})> applyViralTemplate({
    required String projectId,
    required ViralEditTemplate template,
    double noiseDb = -32,
    int minSilenceMs = 600,
    int silencePaddingMs = 120,
  }) async {
    final notes = <String>[];
    for (final step in template.steps) {
      switch (step) {
        case ViralTemplateStep.aiCut:
          final projectResult =
              await ref.read(projectRepositoryProvider).getProject(projectId);
          final clips = switch (projectResult) {
            Success(:final data) => data.videoClips.where((c) => c.lane == 0),
            Failure() => const <VideoClip>[],
          };
          if (clips.isEmpty) {
            notes.add('AI Cut skipped (no clip)');
            break;
          }
          final cut = await aiCutSilence(
            projectId: projectId,
            clipId: clips.first.id,
            noiseDb: noiseDb,
            minSilenceMs: minSilenceMs,
            silencePaddingMs: silencePaddingMs,
          );
          if (cut.errorMessage != null) {
            notes.add('AI Cut: ${cut.errorMessage}');
          } else {
            notes.add('AI Cut · ${cut.pieceCount} clips');
          }
        case ViralTemplateStep.highlightReel:
          final reel = await buildHighlightReel(
            projectId: projectId,
            maxDurationMs: template.highlightTargetSec * 1000,
          );
          if (reel.errorMessage != null) {
            notes.add('Highlights: ${reel.errorMessage}');
          } else {
            notes.add('Highlights · ${reel.keptCount} kept');
          }
        case ViralTemplateStep.intro:
          final pack = introOutroPackById(template.introPackId);
          if (pack == null) {
            notes.add('Intro skipped');
            break;
          }
          final ok = await applyIntroOutroPack(
            projectId: projectId,
            pack: pack,
          );
          notes.add(ok ? 'Intro · ${pack.label}' : 'Intro failed');
        case ViralTemplateStep.outro:
          final pack = introOutroPackById(template.outroPackId);
          if (pack == null) {
            notes.add('Outro skipped');
            break;
          }
          final ok = await applyIntroOutroPack(
            projectId: projectId,
            pack: pack,
          );
          notes.add(ok ? 'Outro · ${pack.label}' : 'Outro failed');
      }
    }
    final summary = notes.isEmpty ? template.label : notes.join(' · ');
    return (ok: true, summary: summary, errorMessage: null);
  }

  /// Appends text layers from an intro/outro [pack].
  Future<bool> applyIntroOutroPack({
    required String projectId,
    required IntroOutroPack pack,
  }) {
    return _enqueueEdit(projectId, () async {
      state = const AsyncLoading();

      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure(:final message, :final code):
          state = AsyncError(
            FailureException(message: message, code: code),
            StackTrace.current,
          );
          return false;
        case Success(:final data):
          final layers = pack.build(data);
          if (layers.isEmpty) {
            state = const AsyncData(null);
            return false;
          }
          var stack = data.resolvedOverlayStack;
          for (final layer in layers) {
            stack = pushOverlayToFront(stack, layer.id);
          }
          final updated = data.copyWith(
            textLayers: [...data.textLayers, ...layers],
            overlayStack: stack,
          );
          final saveResult = await _persistUnqueued(projectId, updated);
          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure(:final message, :final code):
              state = AsyncError(
                FailureException(message: message, code: code),
                StackTrace.current,
              );
              return false;
          }
      }
    });
  }

  /// Captures a cover JPEG at [timelineMs] and stores it on the project.
  Future<bool> setCoverThumbnail({
    required String projectId,
    required int timelineMs,
  }) {
    return _enqueueEdit(projectId, () async {
      state = const AsyncLoading();

      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure(:final message, :final code):
          state = AsyncError(
            FailureException(message: message, code: code),
            StackTrace.current,
          );
          return false;
        case Success(:final data):
          final path = await captureCoverThumbnail(
            project: data,
            timelineMs: timelineMs,
          );
          if (path == null || path.isEmpty) {
            state = AsyncError(
              const FailureException(
                message: 'Could not capture cover frame.',
                code: 'cover_capture_failed',
              ),
              StackTrace.current,
            );
            return false;
          }
          final updated = data.copyWith(coverThumbnailPath: path);
          final saveResult = await _persistUnqueued(projectId, updated);
          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure(:final message, :final code):
              state = AsyncError(
                FailureException(message: message, code: code),
                StackTrace.current,
              );
              return false;
          }
      }
    });
  }

  /// Captures the playhead frame and saves it to the device photo album.
  ///
  /// Returns `true` on success. Does not change project cover.
  Future<bool> capturePlayheadToAlbum({
    required String projectId,
    required int timelineMs,
  }) async {
    try {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final path = await captureCoverThumbnail(
            project: data,
            timelineMs: timelineMs,
            maxWidth: 1920,
            quality: 92,
          );
          if (path == null || path.isEmpty) return false;
          final hasAccess = await Gal.hasAccess();
          if (!hasAccess) {
            final granted = await Gal.requestAccess();
            if (!granted) return false;
          }
          await Gal.putImage(path);
          return true;
      }
    } catch (_) {
      return false;
    }
  }

  /// Adds a text layer to the project at the current playhead position.
  Future<bool> addTextLayer({
    required String projectId,
    required String text,
    required int timelineStartMs,
    int? durationMs,
  }) {
    return _enqueueEdit(projectId, () async {
      state = const AsyncLoading();

      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure(:final message, :final code):
          state = AsyncError(
            FailureException(message: message, code: code),
            StackTrace.current,
          );
          return false;
        case Success(:final data):
          final layer = TextLayer(
            id: TextLayer.newId(),
            text: text,
            timelineStartMs: timelineStartMs,
            durationMs:
                durationMs ?? _defaultOverlayDurationMs(data, timelineStartMs),
            x: 0.0,
            y: -0.22,
            alignment: 'center',
          );
          final updated = data.copyWith(
            textLayers: [...data.textLayers, layer],
            overlayStack:
                pushOverlayToFront(data.resolvedOverlayStack, layer.id),
          );
          final saveResult = await _persistUnqueued(projectId, updated);
          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure(:final message, :final code):
              state = AsyncError(
                FailureException(message: message, code: code),
                StackTrace.current,
              );
              return false;
          }
      }
    });
  }

  /// Updates a text layer's text content.
  Future<bool> updateTextLayer({
    required String projectId,
    required String layerId,
    required String text,
  }) {
    return _enqueueEdit(projectId, () async {
      state = const AsyncLoading();

      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure(:final message, :final code):
          state = AsyncError(
            FailureException(message: message, code: code),
            StackTrace.current,
          );
          return false;
        case Success(:final data):
          final index = data.textLayers.indexWhere((l) => l.id == layerId);
          if (index < 0) {
            state = const AsyncData(null);
            return false;
          }
          final layers = [...data.textLayers];
          layers[index] = layers[index].copyWith(text: text);
          final updated = data.copyWith(textLayers: layers);
          final saveResult = await _persistUnqueued(projectId, updated);
          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure(:final message, :final code):
              state = AsyncError(
                FailureException(message: message, code: code),
                StackTrace.current,
              );
              return false;
          }
      }
    });
  }

  /// Updates a text layer's styling properties.
  Future<bool> updateTextLayerStyle({
    required String projectId,
    required String layerId,
    String? fontFamily,
    int? fontSize,
    bool? bold,
    bool? italic,
    bool? underline,
    String? color,
    String? backgroundColor,
    double? opacity,
    String? strokeColor,
    int? strokeWidth,
    bool? shadowEnabled,
    String? shadowColor,
    double? shadowOpacity,
    int? shadowBlur,
    String? alignment,
    String? animationType,
    int? animationDurationMs,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.textLayers.indexWhere((l) => l.id == layerId);
          if (index < 0) return false;
          final layers = [...data.textLayers];
          layers[index] = layers[index].copyWith(
            fontFamily: fontFamily,
            fontSize: fontSize,
            bold: bold,
            italic: italic,
            underline: underline,
            color: color,
            backgroundColor: backgroundColor,
            opacity: opacity,
            strokeColor: strokeColor,
            strokeWidth: strokeWidth,
            shadowEnabled: shadowEnabled,
            shadowColor: shadowColor,
            shadowOpacity: shadowOpacity,
            shadowBlur: shadowBlur,
            alignment: alignment,
            animationType: animationType,
            animationDurationMs: animationDurationMs,
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(textLayers: layers),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Updates a text layer's animation properties.
  Future<bool> updateTextLayerAnimation({
    required String projectId,
    required String layerId,
    String? inAnimation,
    int? inAnimationDurationMs,
    String? outAnimation,
    int? outAnimationDurationMs,
    String? loopAnimation,
    int? loopAnimationDurationMs,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.textLayers.indexWhere((l) => l.id == layerId);
          if (index < 0) return false;
          final layers = [...data.textLayers];
          layers[index] = layers[index].copyWith(
            inAnimation: inAnimation,
            inAnimationDurationMs: inAnimationDurationMs,
            outAnimation: outAnimation,
            outAnimationDurationMs: outAnimationDurationMs,
            loopAnimation: loopAnimation,
            loopAnimationDurationMs: loopAnimationDurationMs,
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(textLayers: layers),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Updates a text layer's transform properties (position, scale, rotation).
  Future<bool> updateTextLayerTransform({
    required String projectId,
    required String layerId,
    double? x,
    double? y,
    double? scale,
    int? rotation,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.textLayers.indexWhere((l) => l.id == layerId);
          if (index < 0) return false;
          final layers = [...data.textLayers];
          layers[index] = layers[index].copyWith(
            x: x,
            y: y,
            scale: scale,
            rotation: rotation,
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(textLayers: layers),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Updates a text layer with a complete updated layer object.
  ///
  /// Writes are queued so dragging text A then text B cannot lose A's position.
  Future<bool> updateTextLayerComplete({
    required String projectId,
    required TextLayer layer,
  }) {
    return _enqueueEdit(projectId, keepTextMemory: true, () async {
      EditorProject? data =
          ref.read(editorProjectProvider(projectId)).asData?.value;
      final mem = _textLayersMemory[projectId];
      if (data != null && mem != null) {
        data = data.copyWith(textLayers: mem);
      }
      if (data == null) {
        final projectResult =
            await ref.read(projectRepositoryProvider).getProject(projectId);
        switch (projectResult) {
          case Failure():
            return false;
          case Success(:final data):
            final base = mem != null ? data.copyWith(textLayers: mem) : data;
            return _persistTextLayerUnqueued(
              projectId: projectId,
              project: base,
              layer: layer,
            );
        }
      }
      return _persistTextLayerUnqueued(
        projectId: projectId,
        project: data,
        layer: layer,
      );
    });
  }

  Future<bool> _persistTextLayerUnqueued({
    required String projectId,
    required EditorProject project,
    required TextLayer layer,
  }) async {
    final index = project.textLayers.indexWhere((l) => l.id == layer.id);
    if (index < 0) return false;
    final layers = [...project.textLayers];
    layers[index] = layer;
    // Optimistic memory first — next drag sees this immediately, no lag.
    _textLayersMemory[projectId] = layers;
    final saveResult = await _persistUnqueued(
      projectId,
      project.copyWith(textLayers: layers),
    );
    switch (saveResult) {
      case Success():
        // Soft refresh — do NOT await; keeps drag/switch buttery.
        ref.invalidate(editorProjectProvider(projectId));
        return true;
      case Failure():
        return false;
    }
  }

  /// Deletes a text layer by its ID.
  Future<bool> deleteTextLayer({
    required String projectId,
    required String layerId,
  }) {
    return _enqueueEdit(projectId, () async {
      state = const AsyncLoading();

      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure(:final message, :final code):
          state = AsyncError(
            FailureException(message: message, code: code),
            StackTrace.current,
          );
          return false;
        case Success(:final data):
          final remaining =
              data.textLayers.where((l) => l.id != layerId).toList();
          if (remaining.length == data.textLayers.length) {
            state = AsyncError(
              const FailureException(
                message: 'Text layer not found.',
                code: 'NOT_FOUND',
              ),
              StackTrace.current,
            );
            return false;
          }
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(
              textLayers: remaining,
              overlayStack:
                  removeOverlayId(data.resolvedOverlayStack, layerId),
            ),
          );
          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              if (ref.read(liveTextLayerProvider)?.id == layerId) {
                ref.read(liveTextLayerProvider.notifier).state = null;
              }
              ref.invalidate(editorProjectProvider(projectId));
              if (ref.read(selectedTextLayerIdProvider(projectId)) == layerId) {
                ref.read(selectedTextLayerIdProvider(projectId).notifier).state =
                    null;
              }
              return true;
            case Failure(:final message, :final code):
              state = AsyncError(
                FailureException(message: message, code: code),
                StackTrace.current,
              );
              return false;
          }
      }
    });
  }

  /// Duplicates a text layer immediately after the original.
  Future<bool> duplicateTextLayer({
    required String projectId,
    required String layerId,
  }) {
    return _enqueueEdit(projectId, () async {
      state = const AsyncLoading();

      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure(:final message, :final code):
          state = AsyncError(
            FailureException(message: message, code: code),
            StackTrace.current,
          );
          return false;
        case Success(:final data):
          final index = data.textLayers.indexWhere((l) => l.id == layerId);
          if (index < 0) {
            state = AsyncError(
              const FailureException(
                message: 'Text layer not found.',
                code: 'NOT_FOUND',
              ),
              StackTrace.current,
            );
            return false;
          }
          final layer = data.textLayers[index];
          final copy = layer.copyWith(
            id: TextLayer.newId(),
            timelineStartMs: layer.timelineStartMs + layer.durationMs,
          );
          final layers = [...data.textLayers];
          layers.insert(index + 1, copy);
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(
              textLayers: layers,
              overlayStack:
                  pushOverlayToFront(data.resolvedOverlayStack, copy.id),
            ),
          );
          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              ref.invalidate(editorProjectProvider(projectId));
              ref.read(selectedTextLayerIdProvider(projectId).notifier).state =
                  copy.id;
              return true;
            case Failure(:final message, :final code):
              state = AsyncError(
                FailureException(message: message, code: code),
                StackTrace.current,
              );
              return false;
          }
      }
    });
  }

  /// Applies trim in/out for a text layer.
  Future<bool> applyTextTrim({
    required String projectId,
    required String layerId,
    required int trimStartMs,
    required int trimEndMs,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.textLayers.indexWhere((l) => l.id == layerId);
          if (index < 0) return false;
          final layer = data.textLayers[index];

          // Clamp trim values to valid range
          final clampedStart = trimStartMs.clamp(0, layer.durationMs - 100);
          final clampedEnd =
              trimEndMs.clamp(clampedStart + 100, layer.durationMs);

          final layers = [...data.textLayers];
          layers[index] = layer.copyWith(
            trimStartMs: clampedStart,
            trimEndMs: clampedEnd,
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(textLayers: layers),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Moves a text layer on the timeline.
  Future<bool> moveTextLayer({
    required String projectId,
    required String layerId,
    required int timelineStartMs,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.textLayers.indexWhere((l) => l.id == layerId);
          if (index < 0) return false;
          final layers = [...data.textLayers];
          layers[index] = layers[index].copyWith(
            timelineStartMs: timelineStartMs.clamp(0, data.timelineDurationMs),
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(textLayers: layers),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Picks a gallery video and adds it as a picture-in-picture overlay.
  Future<bool> addPipLayer({
    required String projectId,
    required int timelineStartMs,
    BuildContext? context,
  }) async {
    state = const AsyncLoading();

    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        project = data;
    }

    final importResult = await ref
        .read(mediaImportRepositoryProvider)
        .importVideosFromGallery(
          projectId: projectId,
          existingClips: const [],
        );

    switch (importResult) {
      case Failure(:final message, :final code):
        if (code == 'CANCELLED') {
          state = const AsyncData(null);
          return false;
        }
        if (code == 'PERMISSION_PERMANENTLY_DENIED' &&
            context != null &&
            context.mounted) {
          final open = await showCustomDialog(
            context: context,
            title: 'Gallery access needed',
            message:
                'Video library permission is turned off. Open Settings to '
                'allow access so you can add a PIP clip.',
            confirmLabel: 'Open Settings',
            cancelLabel: 'Not now',
          );
          if (open == true) {
            await const PermissionService().openAppSettingsPage();
          }
        }
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        if (data.isEmpty) {
          state = const AsyncData(null);
          return false;
        }
        final source = data.first;
        final projectMs = project.timelineDurationMs;
        final defaultVisible = source.sourceDurationMs.clamp(1000, 8000);
        final maxStart =
            projectMs > 0 ? (projectMs - 500).clamp(0, projectMs) : 0;
        final start = timelineStartMs.clamp(0, maxStart);
        final visible = defaultVisible.clamp(
          500,
          source.sourceDurationMs,
        );
        final layer = PipLayer(
          id: PipLayer.newId(),
          sourcePath: source.sourcePath,
          sourceDurationMs: source.sourceDurationMs,
          trimStartMs: 0,
          trimEndMs: source.sourceDurationMs,
          timelineStartMs: start,
          durationMs: visible,
          thumbnailPath: source.thumbnailPath,
          originalFileName: source.originalFileName,
          isImage: false,
        );
        return _saveNewPipLayer(projectId: projectId, project: project, layer: layer);
    }
  }

  /// Picks a gallery image and adds it as a still PIP overlay.
  Future<bool> addPipImageLayer({
    required String projectId,
    required int timelineStartMs,
    BuildContext? context,
  }) async {
    state = const AsyncLoading();

    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        project = data;
    }

    final import = await ref
        .read(stickerImportRepositoryProvider)
        .importStickerFromGallery();
    switch (import) {
      case Failure(:final message, :final code):
        if (code == 'CANCELLED') {
          state = const AsyncData(null);
          return false;
        }
        if (code == 'PERMISSION_PERMANENTLY_DENIED' &&
            context != null &&
            context.mounted) {
          final open = await showCustomDialog(
            context: context,
            title: 'Gallery access needed',
            message:
                'Photo library permission is turned off. Open Settings to '
                'allow access so you can add a PIP image.',
            confirmLabel: 'Open Settings',
            cancelLabel: 'Not now',
          );
          if (open == true) {
            await const PermissionService().openAppSettingsPage();
          }
        }
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        final projectMs = project.timelineDurationMs;
        final maxStart =
            projectMs > 0 ? (projectMs - 500).clamp(0, projectMs) : 0;
        final start = timelineStartMs.clamp(0, maxStart);
        final visible = (projectMs > 0 ? projectMs.clamp(2000, 8000) : 3000);
        final layer = PipLayer(
          id: PipLayer.newId(),
          sourcePath: data.source,
          sourceDurationMs: visible,
          trimStartMs: 0,
          trimEndMs: visible,
          timelineStartMs: start,
          durationMs: visible,
          thumbnailPath: data.thumbnail,
          originalFileName: data.name,
          isImage: true,
          muted: true,
        );
        return _saveNewPipLayer(
          projectId: projectId,
          project: project,
          layer: layer,
        );
    }
  }

  Future<bool> _saveNewPipLayer({
    required String projectId,
    required EditorProject project,
    required PipLayer layer,
  }) async {
    final updated = project.copyWith(
      pipLayers: [...project.pipLayers, layer],
      overlayStack:
          pushOverlayToFront(project.resolvedOverlayStack, layer.id),
    );
    final saveResult =
        await _persist(projectId, updated);
    switch (saveResult) {
      case Success():
        state = const AsyncData(null);
        ref.invalidate(editorProjectProvider(projectId));
        ref.read(selectedPipLayerIdProvider(projectId).notifier).state =
            layer.id;
        return true;
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
    }
  }

  /// Deletes a PIP overlay from the project.
  Future<bool> deletePipLayer({
    required String projectId,
    required String layerId,
  }) {
    return _enqueueEdit(projectId, () async {
      try {
        final projectResult =
            await ref.read(projectRepositoryProvider).getProject(projectId);
        switch (projectResult) {
          case Failure():
            return false;
          case Success(:final data):
            final remaining =
                data.pipLayers.where((l) => l.id != layerId).toList();
            if (remaining.length == data.pipLayers.length) return false;
            final saveResult = await _persistUnqueued(
              projectId,
              data.copyWith(
                pipLayers: remaining,
                overlayStack:
                    removeOverlayId(data.resolvedOverlayStack, layerId),
              ),
            );
            switch (saveResult) {
              case Success():
                ref.read(selectedPipLayerIdProvider(projectId).notifier).state =
                    null;
                if (state.isLoading) {
                  state = const AsyncData(null);
                }
                ref.invalidate(editorProjectProvider(projectId));
                return true;
              case Failure():
                return false;
            }
        }
      } catch (_) {
        return false;
      }
    });
  }

  /// Updates PIP position / scale / mute / timing.
  Future<bool> updatePipLayer({
    required String projectId,
    required PipLayer layer,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.pipLayers.indexWhere((l) => l.id == layer.id);
          if (index < 0) return false;
          final layers = [...data.pipLayers];
          layers[index] = layer;
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(pipLayers: layers),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Adds a sticker layer to the project at the current playhead position.
  Future<bool> addStickerLayer({
    required String projectId,
    required String stickerId,
    required int timelineStartMs,
    int? durationMs,
  }) {
    return _enqueueEdit(projectId, () async {
      state = const AsyncLoading();

      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure(:final message, :final code):
          state = AsyncError(
            FailureException(message: message, code: code),
            StackTrace.current,
          );
          return false;
        case Success(:final data):
          final stickerResult = await ref
              .read(stickerRepositoryProvider)
              .getStickerById(stickerId);
          String? glyph;
          String? sourcePath;
          String? lottieAssetPath;
          var isAnimated = false;
          switch (stickerResult) {
            case Success(:final data):
              if (data.isEmoji) {
                glyph = data.source;
              } else if (data.isLottie) {
                lottieAssetPath = data.source;
              } else {
                // Local files, assets, and remote GIF/image URLs.
                sourcePath = data.source;
                isAnimated = data.isGif || data.isAnimated;
              }
            case Failure():
              break;
          }
          final layer = StickerLayer(
            id: StickerLayer.newId(),
            stickerId: stickerId,
            timelineStartMs: timelineStartMs,
            durationMs:
                durationMs ?? _defaultOverlayDurationMs(data, timelineStartMs),
            glyph: glyph,
            sourcePath: sourcePath,
            isAnimated: isAnimated,
            lottieAssetPath: lottieAssetPath,
            x: 0.12,
            y: -0.18,
          );
          final updated = data.copyWith(
            stickerLayers: [...data.stickerLayers, layer],
            overlayStack:
                pushOverlayToFront(data.resolvedOverlayStack, layer.id),
          );
          final saveResult = await _persistUnqueued(projectId, updated);
          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure(:final message, :final code):
              state = AsyncError(
                FailureException(message: message, code: code),
                StackTrace.current,
              );
              return false;
          }
      }
    });
  }

  /// Replaces the sticker asset on an existing layer (keeps transform/timing).
  Future<bool> replaceStickerLayerContent({
    required String projectId,
    required String layerId,
    required String stickerId,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.stickerLayers.indexWhere((l) => l.id == layerId);
          if (index < 0) return false;
          final stickerResult = await ref
              .read(stickerRepositoryProvider)
              .getStickerById(stickerId);
          String? glyph;
          String? sourcePath;
          String? lottieAssetPath;
          var isAnimated = false;
          switch (stickerResult) {
            case Success(:final data):
              if (data.isEmoji) {
                glyph = data.source;
              } else if (data.isLottie) {
                lottieAssetPath = data.source;
              } else {
                sourcePath = data.source;
                isAnimated = data.isGif || data.isAnimated;
              }
            case Failure():
              return false;
          }
          final layer = data.stickerLayers[index];
          final layers = [...data.stickerLayers];
          layers[index] = StickerLayer(
            id: layer.id,
            stickerId: stickerId,
            timelineStartMs: layer.timelineStartMs,
            durationMs: layer.durationMs,
            trimStartMs: layer.trimStartMs,
            trimEndMs: layer.trimEndMs,
            x: layer.x,
            y: layer.y,
            scale: layer.scale,
            rotation: layer.rotation,
            opacity: layer.opacity,
            blendMode: layer.blendMode,
            glyph: glyph,
            sourcePath: sourcePath,
            isAnimated: isAnimated,
            lottieAssetPath: lottieAssetPath,
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(stickerLayers: layers),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              final live = ref.read(liveStickerTimelineLayerProvider);
              if (live?.id == layerId) {
                ref.read(liveStickerTimelineLayerProvider.notifier).state =
                    null;
              }
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Deletes a sticker layer from the project, canvas, and timeline.
  Future<bool> deleteStickerLayer({
    required String projectId,
    required String layerId,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final remaining =
              data.stickerLayers.where((l) => l.id != layerId).toList();
          if (remaining.length == data.stickerLayers.length) return false;
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(
              stickerLayers: remaining,
              overlayStack:
                  removeOverlayId(data.resolvedOverlayStack, layerId),
            ),
          );
          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              ref.invalidate(editorProjectProvider(projectId));
              if (ref.read(selectedStickerLayerIdProvider(projectId)) ==
                  layerId) {
                ref
                    .read(selectedStickerLayerIdProvider(projectId).notifier)
                    .state = null;
              }
              final live = ref.read(liveStickerTimelineLayerProvider);
              if (live?.id == layerId) {
                ref.read(liveStickerTimelineLayerProvider.notifier).state =
                    null;
              }
              return true;
            case Failure(:final message, :final code):
              state = AsyncError(
                FailureException(message: message, code: code),
                StackTrace.current,
              );
              return false;
          }
      }
    });
  }

  /// Duplicates a sticker layer, preserving source, transform, duration, and opacity.
  Future<bool> duplicateStickerLayer({
    required String projectId,
    required String layerId,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.stickerLayers.indexWhere((l) => l.id == layerId);
          if (index < 0) return false;
          final layer = data.stickerLayers[index];
          final copy = layer.duplicated(
            id: StickerLayer.uniqueId(data.stickerLayers.map((l) => l.id)),
          );
          final layers = [...data.stickerLayers];
          layers.insert(index + 1, copy);
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(
              stickerLayers: layers,
              overlayStack:
                  pushOverlayToFront(data.resolvedOverlayStack, copy.id),
            ),
          );
          switch (saveResult) {
            case Success():
              state = const AsyncData(null);
              ref.invalidate(editorProjectProvider(projectId));
              ref
                  .read(selectedStickerLayerIdProvider(projectId).notifier)
                  .state = copy.id;
              return true;
            case Failure(:final message, :final code):
              state = AsyncError(
                FailureException(message: message, code: code),
                StackTrace.current,
              );
              return false;
          }
      }
    });
  }

  /// Reorders a sticker (or other overlay) on the shared overlay stack.
  Future<bool> reorderOverlay({
    required String projectId,
    required String overlayId,
    required OverlayOrderOp op,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final known = data.knownOverlayIds.toSet();
          if (!known.contains(overlayId)) return false;
          final next = applyOverlayOrder(
            stack: data.resolvedOverlayStack,
            id: overlayId,
            op: op,
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(overlayStack: next),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Moves a sticker layer to a new timeline position.
  Future<bool> moveStickerLayer({
    required String projectId,
    required String layerId,
    required int timelineStartMs,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.stickerLayers.indexWhere((l) => l.id == layerId);
          if (index < 0) return false;

          final layer = data.stickerLayers[index];
          final projectMs = data.videoClips.fold<int>(
            0,
            (sum, c) => sum + c.visibleDurationMs,
          );
          final visible = layer.visibleDurationMs;
          final maxStart = projectMs > 0 ? projectMs - visible : null;
          final clampedStart = clampStickerTimelineStartMs(
            timelineStartMs,
            maxStartMs: maxStart,
          );
          final updated = layer.copyWith(timelineStartMs: clampedStart);
          final layers = [...data.stickerLayers];
          layers[index] = updated;

          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(stickerLayers: layers),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Applies start/end duration for a sticker clip.
  Future<bool> applyStickerTrim({
    required String projectId,
    required String layerId,
    required int timelineStartMs,
    required int trimStartMs,
    required int trimEndMs,
    required int durationMs,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.stickerLayers.indexWhere((l) => l.id == layerId);
          if (index < 0) return false;
          final layer = data.stickerLayers[index];
          final projectMs = data.videoClips.fold<int>(
            0,
            (sum, c) => sum + c.visibleDurationMs,
          );
          const minVisible = kMinTrimDurationMs;
          var nextDuration = durationMs < minVisible ? minVisible : durationMs;
          final maxStart = projectMs > 0 ? projectMs - minVisible : null;
          var nextStart = clampStickerTimelineStartMs(
            timelineStartMs,
            maxStartMs: maxStart,
          );
          if (projectMs > 0 && nextStart + nextDuration > projectMs) {
            nextDuration = (projectMs - nextStart).clamp(minVisible, projectMs);
          }
          var nextTrimStart = trimStartMs.clamp(0, nextDuration - minVisible);
          var nextTrimEnd =
              trimEndMs.clamp(nextTrimStart + minVisible, nextDuration);
          if (nextTrimEnd - nextTrimStart < minVisible) {
            nextTrimEnd = nextTrimStart + minVisible;
          }
          final layers = [...data.stickerLayers];
          layers[index] = layer.copyWith(
            timelineStartMs: nextStart,
            durationMs: nextDuration,
            trimStartMs: nextTrimStart,
            trimEndMs: nextTrimEnd,
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(stickerLayers: layers),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Updates a sticker layer's properties.
  Future<bool> updateStickerLayer({
    required String projectId,
    required StickerLayer layer,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.stickerLayers.indexWhere((l) => l.id == layer.id);
          if (index < 0) return false;

          final layers = [...data.stickerLayers];
          layers[index] = layer;

          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(stickerLayers: layers),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Splits a text layer at the playhead position.
  Future<bool> splitTextLayer({
    required String projectId,
    required String layerId,
    required int playheadTimelineMs,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index = data.textLayers.indexWhere((l) => l.id == layerId);
          if (index < 0) return false;
          final layer = data.textLayers[index];

          final start = layer.timelineStartMs;
          final end = start + layer.visibleDurationMs;
          if (playheadTimelineMs <= start || playheadTimelineMs >= end) {
            return false;
          }

          final localSplitMs = playheadTimelineMs - start;
          const minDurationMs = 500; // Minimum duration for split
          if (localSplitMs < minDurationMs ||
              (layer.visibleDurationMs - localSplitMs) < minDurationMs) {
            return false;
          }

          final left = layer.copyWith(
            durationMs: localSplitMs,
            trimEndMs: localSplitMs,
          );
          final right = layer.copyWith(
            id: TextLayer.newId(),
            timelineStartMs: playheadTimelineMs,
            durationMs: layer.visibleDurationMs - localSplitMs,
            trimStartMs: 0,
            trimEndMs: layer.visibleDurationMs - localSplitMs,
          );

          final layers = [...data.textLayers];
          layers[index] = left;
          layers.insert(index + 1, right);

          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(
              textLayers: layers,
              overlayStack:
                  pushOverlayToFront(data.resolvedOverlayStack, right.id),
            ),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              ref.read(selectedTextLayerIdProvider(projectId).notifier).state =
                  right.id;
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Imports a custom sticker from the device gallery.
  Future<Result<String>> importCustomSticker({
    BuildContext? context,
  }) async {
    final importResult = await ref.read(stickerImportRepositoryProvider).importStickerFromGallery();
    
    switch (importResult) {
      case Failure(:final message, :final code):
        if (code == 'CANCELLED') {
          return const Failure(
            message: 'Import cancelled.',
            code: 'CANCELLED',
          );
        }
        if (code == 'PERMISSION_PERMANENTLY_DENIED' &&
            context != null &&
            context.mounted) {
          final open = await showCustomDialog(
            context: context,
            title: 'Gallery access needed',
            message:
                'Photo library permission is turned off. Open Settings to '
                'allow access so you can import custom stickers.',
            confirmLabel: 'Open Settings',
            cancelLabel: 'Not now',
          );
          if (open == true) {
            await const PermissionService().openAppSettingsPage();
          }
        }
        return Failure(message: message, code: code);
      case Success(:final data):
        // Now import via sticker repository to copy file and create persistent sticker
        final stickerRepoResult = await ref.read(stickerRepositoryProvider).importCustomSticker(
          sourcePath: data.source,
          fileName: data.name,
        );
        
        switch (stickerRepoResult) {
          case Failure(:final message, :final code):
            return Failure(message: message, code: code);
          case Success(:final data):
            await ref
                .read(recentlyUsedStickersProvider.notifier)
                .addToRecentlyUsed(data.id);
            ref.invalidate(stickersProvider);
            return Success(data.id);
        }
    }
  }

  /// Persists [updated] and records the on-disk snapshot for undo.
  /// Transcribes every video clip and drops subtitle text layers on top.
  ///
  /// [languageCode] is an optional ISO-639-1 hint. [onProgress] reports 0…1 as
  /// clips are processed. Returns the number of captions added, or a failure
  /// message the UI can show directly.
  Future<({int captionCount, String? errorMessage, String? warningMessage})>
      autoCaptionProject({
    required String projectId,
    String? languageCode,
    CaptionStyle style = CaptionStyle.classic,
    bool includeVoiceovers = true,
    void Function(double progress)? onProgress,
  }) async {
    final stt = ref.read(speechToTextRepositoryProvider);
    if (!stt.isConfigured) {
      return (
        captionCount: 0,
        errorMessage:
            'Auto Caption needs a speech service key before it can run.',
        warningMessage: null,
      );
    }

    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message):
        return (
          captionCount: 0,
          errorMessage: message,
          warningMessage: null,
        );
      case Success(:final data):
        project = data;
    }

    final clips = project.videoClips;
    if (clips.isEmpty) {
      return (
        captionCount: 0,
        errorMessage: 'Add a video first.',
        warningMessage: null,
      );
    }

    // Muted or silenced tracks contribute nothing the viewer can hear.
    final voiceTracks = includeVoiceovers
        ? project.audioTracks
            .where((track) => !track.muted && track.volume > 0.01)
            .toList()
        : const <AudioTrack>[];

    // Original clip audio is skipped when the project mutes it, unless there
    // is no other speech source to fall back on.
    final useClipAudio =
        !project.originalAudioMuted || voiceTracks.isEmpty;
    final sourceCount = (useClipAudio ? clips.length : 0) + voiceTracks.length;
    if (sourceCount == 0) {
      return (
        captionCount: 0,
        errorMessage: 'No audible speech to caption.',
        warningMessage: null,
      );
    }

    final cues = <CaptionCue>[];
    String? lastError;
    var failedSources = 0;
    var done = 0;

    void reportProgress() {
      done++;
      onProgress?.call((done / sourceCount) * 0.9);
    }

    if (useClipAudio) {
      for (final clip in clips) {
        final audioPath =
            await bakeClipAudioForStt(projectId: projectId, clip: clip);
        // No audio stream on this clip — nothing to transcribe, keep going.
        if (audioPath == null) {
          reportProgress();
          continue;
        }

        final sourceSpanMs = clip.playsReversedBake
            ? clip.visibleDurationMs
            : clip.trimmedSourceDurationMs;
        final result = await stt.transcribe(
          audioPath: audioPath,
          audioDurationMs: sourceSpanMs,
          languageCode: languageCode,
        );
        switch (result) {
          case Failure(:final message):
            lastError = message;
            failedSources++;
          case Success(:final data):
            cues.addAll(
              _offsetCues(
                data,
                timelineStartMs: clip.timelineStartMs,
                sourceSpanMs: sourceSpanMs,
                timelineSpanMs: clip.visibleDurationMs,
              ),
            );
        }
        reportProgress();
      }
    }

    for (final track in voiceTracks) {
      final audioPath =
          await bakeAudioTrackForStt(projectId: projectId, track: track);
      if (audioPath == null) {
        reportProgress();
        continue;
      }

      final sourceSpanMs = track.trimmedSourceDurationMs;
      final result = await stt.transcribe(
        audioPath: audioPath,
        audioDurationMs: sourceSpanMs,
        languageCode: languageCode,
      );
      switch (result) {
        case Failure(:final message):
          lastError = message;
          failedSources++;
        case Success(:final data):
          cues.addAll(
            _offsetCues(
              data,
              timelineStartMs: track.timelineStartMs,
              sourceSpanMs: sourceSpanMs,
              timelineSpanMs: track.visibleDurationMs,
            ),
          );
      }
      reportProgress();
    }

    unawaited(clearSttCache(projectId));
    onProgress?.call(0.95);

    if (cues.isEmpty) {
      return (
        captionCount: 0,
        errorMessage: lastError ?? 'No speech found in this project.',
        warningMessage: null,
      );
    }

    final timelineEndMs = clips.fold<int>(0, (max, clip) {
      final end = clip.timelineStartMs + clip.visibleDurationMs;
      return end > max ? end : max;
    });
    final normalized =
        normalizeCaptionCues(cues, videoDurationMs: timelineEndMs);
    if (normalized.isEmpty) {
      return (
        captionCount: 0,
        errorMessage: 'No speech found in this project.',
        warningMessage: null,
      );
    }

    // Some sources failed but others produced text — keep what we got and say
    // which part is missing rather than throwing the whole run away.
    final warning = failedSources > 0
        ? '$failedSources of $sourceCount parts failed: ${lastError ?? 'unknown error'}'
        : null;

    // Re-running replaces the previous batch instead of stacking on top of it.
    final removedCaptionIds = {
      for (final layer in project.textLayers)
        if (layer.isCaption) layer.id,
    };
    final newCaptionLayers = [
      for (final cue in normalized) captionCueToTextLayer(cue, style: style),
    ];
    final layers = [
      ...project.textLayers.where((layer) => !layer.isCaption),
      ...newCaptionLayers,
    ];
    final nextStack = [
      for (final id in project.resolvedOverlayStack)
        if (!removedCaptionIds.contains(id)) id,
      for (final layer in newCaptionLayers) layer.id,
    ];
    final saveResult = await _persist(
      projectId,
      project.copyWith(textLayers: layers, overlayStack: nextStack),
    );
    switch (saveResult) {
      case Failure(:final message):
        return (
          captionCount: 0,
          errorMessage: message,
          warningMessage: null,
        );
      case Success():
        _textLayersMemory[projectId] = layers;
        final live = ref.read(liveTextLayerProvider);
        if (live != null && removedCaptionIds.contains(live.id)) {
          ref.read(liveTextLayerProvider.notifier).state = null;
        }
        final selectedId = ref.read(selectedTextLayerIdProvider(projectId));
        if (selectedId != null && removedCaptionIds.contains(selectedId)) {
          ref.read(selectedTextLayerIdProvider(projectId).notifier).state = null;
        }
        ref.invalidate(editorProjectProvider(projectId));
        onProgress?.call(1);
        return (
          captionCount: normalized.length,
          errorMessage: null,
          warningMessage: warning,
        );
    }
  }

  /// Splits the video track at every position in [beatTimelineMs].
  ///
  /// Positions are timeline milliseconds. Beats that land inside a reversed
  /// clip are skipped, because re-cutting one needs a fresh reverse bake per
  /// piece. Everything is cut in memory and saved once, so the whole sync is a
  /// single undo step.
  Future<({int cutCount, String? errorMessage})> syncCutsToBeat({
    required String projectId,
    required List<int> beatTimelineMs,
  }) async {
    if (beatTimelineMs.isEmpty) {
      return (cutCount: 0, errorMessage: 'No beats to cut on.');
    }

    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message):
        return (cutCount: 0, errorMessage: message);
      case Success(:final data):
        project = data;
    }

    if (project.videoClips.isEmpty) {
      return (cutCount: 0, errorMessage: 'Add a video first.');
    }

    var clips = recalculateTimelinePositions([...project.videoClips]);
    final beats = [...beatTimelineMs]..sort();
    var cuts = 0;
    var skippedReversed = 0;

    for (final beat in beats) {
      final index = clips.indexWhere(
        (clip) =>
            beat > clip.timelineStartMs &&
            beat < clip.timelineStartMs + clip.visibleDurationMs,
      );
      if (index < 0) continue;
      if (clips[index].reversed) {
        skippedReversed++;
        continue;
      }

      final split = splitVideoClipAtPlayhead(
        clip: clips[index],
        playheadTimelineMs: beat,
      );
      // Null means the cut would leave a piece below the minimum length.
      if (split == null) continue;

      final next = [...clips];
      next[index] = split.left;
      next.insert(index + 1, split.right);
      // Positions must be refreshed before the next beat is located.
      clips = recalculateTimelinePositions(next);
      cuts++;
    }

    if (cuts == 0) {
      return (
        cutCount: 0,
        errorMessage: skippedReversed > 0
            ? 'Beats only landed on reversed clips, which cannot be cut.'
            : 'No beat landed inside a clip.',
      );
    }

    final saveResult =
        await _persist(projectId, project.copyWith(videoClips: clips));
    switch (saveResult) {
      case Failure(:final message):
        return (cutCount: 0, errorMessage: message);
      case Success():
        ref.invalidate(editorProjectProvider(projectId));
        return (
          cutCount: cuts,
          errorMessage: skippedReversed > 0
              ? '$skippedReversed beats skipped on reversed clips'
              : null,
        );
    }
  }

  /// Restyles every existing Auto Caption layer without re-transcribing.
  Future<bool> restyleCaptions({
    required String projectId,
    required CaptionStyle style,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          if (!data.textLayers.any((layer) => layer.isCaption)) return false;
          final layers = [
            for (final layer in data.textLayers)
              if (!layer.isCaption)
                layer
              else
                // Keep id, timing, words, and user's manual canvas position/
                // scale/rotation/alignment; swap only the caption look.
                captionCueToTextLayer(
                  CaptionCue(
                    startMs: layer.timelineStartMs,
                    endMs: layer.timelineStartMs + layer.durationMs,
                    text: layer.text,
                    words: layer.words,
                  ),
                  style: style,
                ).copyWith(
                  id: layer.id,
                  words: layer.words,
                  x: layer.x,
                  y: layer.y,
                  scale: layer.scale,
                  rotation: layer.rotation,
                  alignment: layer.alignment,
                  trimStartMs: layer.trimStartMs,
                  trimEndMs: layer.trimEndMs,
                ),
          ];
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(textLayers: layers),
          );
          switch (saveResult) {
            case Failure():
              return false;
            case Success():
              _textLayersMemory[projectId] = layers;
              final live = ref.read(liveTextLayerProvider);
              if (live != null && live.isCaption) {
                ref.read(liveTextLayerProvider.notifier).state = null;
              }
              ref.invalidate(editorProjectProvider(projectId));
              return true;
          }
      }
    });
  }

  /// Builds title / hashtags / description from Auto Caption text.
  Future<({CaptionSharePack? pack, String? errorMessage})> generateSharePack({
    required String projectId,
    String? languageCode,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    switch (projectResult) {
      case Failure(:final message):
        return (pack: null, errorMessage: message);
      case Success(:final data):
        final captions = data.textLayers.where((l) => l.isCaption).toList()
          ..sort((a, b) => a.timelineStartMs.compareTo(b.timelineStartMs));
        final transcript = captions.map((l) => l.text.trim()).join(' ').trim();
        final result = await ref.read(llmRepositoryProvider).generateSharePack(
              transcript: transcript,
              languageCode: languageCode,
            );
        switch (result) {
          case Failure(:final message):
            return (pack: null, errorMessage: message);
          case Success(:final data):
            return (pack: data, errorMessage: null);
        }
    }
  }

  /// Rewrites Auto Caption lines into shorter hooks (keeps timing).
  Future<({int updatedCount, String? errorMessage})> rewriteCaptionHooks({
    required String projectId,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    switch (projectResult) {
      case Failure(:final message):
        return (updatedCount: 0, errorMessage: message);
      case Success(:final data):
        final project = data;
        final captions = [
          for (final layer in project.textLayers)
            if (layer.isCaption) layer,
        ];
        if (captions.isEmpty) {
          return (
            updatedCount: 0,
            errorMessage: 'Add Auto Captions first.',
          );
        }
        final result = await ref
            .read(llmRepositoryProvider)
            .rewriteHooks([for (final c in captions) c.text]);
        switch (result) {
          case Failure(:final message):
            return (updatedCount: 0, errorMessage: message);
          case Success(:final data):
            final lines = data;
            var i = 0;
            final next = <TextLayer>[];
            for (final layer in project.textLayers) {
              if (!layer.isCaption) {
                next.add(layer);
                continue;
              }
              final text = i < lines.length ? lines[i] : layer.text;
              i++;
              next.add(
                layer.copyWith(
                  text: text.isEmpty ? layer.text : text,
                  words: const [],
                ),
              );
            }
            final saveResult = await _persist(
              projectId,
              project.copyWith(textLayers: next),
            );
            switch (saveResult) {
              case Failure(:final message):
                return (updatedCount: 0, errorMessage: message);
              case Success():
                _textLayersMemory[projectId] = next;
                ref.invalidate(editorProjectProvider(projectId));
                return (updatedCount: captions.length, errorMessage: null);
            }
        }
    }
  }

  /// Translates Auto Captions into [languageCode].
  Future<({int updatedCount, String? errorMessage})> translateCaptions({
    required String projectId,
    required String languageCode,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    switch (projectResult) {
      case Failure(:final message):
        return (updatedCount: 0, errorMessage: message);
      case Success(:final data):
        final project = data;
        final captions = [
          for (final layer in project.textLayers)
            if (layer.isCaption) layer,
        ];
        if (captions.isEmpty) {
          return (
            updatedCount: 0,
            errorMessage: 'Add Auto Captions first.',
          );
        }
        final result = await ref.read(llmRepositoryProvider).translateLines(
              lines: [for (final c in captions) c.text],
              languageCode: languageCode,
            );
        switch (result) {
          case Failure(:final message):
            return (updatedCount: 0, errorMessage: message);
          case Success(:final data):
            final lines = data;
            var i = 0;
            final next = <TextLayer>[];
            for (final layer in project.textLayers) {
              if (!layer.isCaption) {
                next.add(layer);
                continue;
              }
              final text = i < lines.length ? lines[i] : layer.text;
              i++;
              next.add(
                layer.copyWith(
                  text: text.isEmpty ? layer.text : text,
                  words: const [],
                ),
              );
            }
            final saveResult = await _persist(
              projectId,
              project.copyWith(textLayers: next),
            );
            switch (saveResult) {
              case Failure(:final message):
                return (updatedCount: 0, errorMessage: message);
              case Success():
                _textLayersMemory[projectId] = next;
                ref.invalidate(editorProjectProvider(projectId));
                return (updatedCount: captions.length, errorMessage: null);
            }
        }
    }
  }

  /// Adds an ElevenLabs voiceover from captions (or [scriptOverride]).
  Future<({bool ok, String? errorMessage})> addAiVoiceover({
    required String projectId,
    int timelineStartMs = 0,
    String? scriptOverride,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message):
        return (ok: false, errorMessage: message);
      case Success(:final data):
        project = data;
    }

    var script = scriptOverride?.trim() ?? '';
    if (script.isEmpty) {
      final captions = project.textLayers.where((l) => l.isCaption).toList()
        ..sort((a, b) => a.timelineStartMs.compareTo(b.timelineStartMs));
      script = captions.map((l) => l.text.trim()).join(' ').trim();
    }
    if (script.isEmpty) {
      return (
        ok: false,
        errorMessage: 'Add Auto Captions first, or generate Share Copy.',
      );
    }

    final tts = await ref.read(ttsRepositoryProvider).synthesizeToFile(
          projectId: projectId,
          text: script,
          fileStem: 'ai_voice',
        );
    late final String audioPath;
    switch (tts) {
      case Failure(:final message):
        return (ok: false, errorMessage: message);
      case Success(:final data):
        audioPath = data;
    }

    final durationMs = await _probeAudioDurationMs(audioPath);
    if (durationMs < 200) {
      return (ok: false, errorMessage: 'AI Voice audio was too short.');
    }

    final track = AudioTrack(
      id: AudioTrack.newId(),
      sourcePath: audioPath,
      sourceDurationMs: durationMs,
      trimEndMs: durationMs,
      timelineStartMs: clampAudioTimelineStartMs(timelineStartMs),
      lane: 1,
      originalFileName: 'AI Voice',
    );
    final tracks = [...project.audioTracks, track];
    final saveResult =
        await _persist(projectId, project.copyWith(audioTracks: tracks));
    switch (saveResult) {
      case Failure(:final message):
        return (ok: false, errorMessage: message);
      case Success():
        ref.invalidate(editorProjectProvider(projectId));
        ref.read(selectedAudioTrackIdProvider(projectId).notifier).state =
            track.id;
        ref.read(audioLanesExpandedProvider.notifier).state = true;
        return (ok: true, errorMessage: null);
    }
  }

  Future<int> _probeAudioDurationMs(String path) async {
    final player = AudioPlayer();
    try {
      final duration = await player
          .setFilePath(path)
          .timeout(const Duration(seconds: 8));
      return duration?.inMilliseconds ?? 0;
    } catch (_) {
      return 0;
    } finally {
      await player.dispose();
    }
  }

  /// Removes every Auto Caption layer, leaving hand-written text alone.
  ///
  /// Returns how many captions were deleted.
  Future<int> clearCaptions(String projectId) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return 0;
        case Success(:final data):
          final removedIds = {
            for (final layer in data.textLayers)
              if (layer.isCaption) layer.id,
          };
          final layers =
              data.textLayers.where((layer) => !layer.isCaption).toList();
          final removed = removedIds.length;
          if (removed == 0) return 0;

          final nextStack = [
            for (final id in data.resolvedOverlayStack)
              if (!removedIds.contains(id)) id,
          ];
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(textLayers: layers, overlayStack: nextStack),
          );
          switch (saveResult) {
            case Failure():
              return 0;
            case Success():
              _textLayersMemory[projectId] = layers;
              final live = ref.read(liveTextLayerProvider);
              if (live != null && removedIds.contains(live.id)) {
                ref.read(liveTextLayerProvider.notifier).state = null;
              }
              ref.read(selectedTextLayerIdProvider(projectId).notifier).state =
                  null;
              ref.invalidate(editorProjectProvider(projectId));
              return removed;
          }
      }
    });
  }

  /// Shifts engine-relative [cues] onto the timeline, correcting for speed.
  List<CaptionCue> _offsetCues(
    List<CaptionCue> cues, {
    required int timelineStartMs,
    required int sourceSpanMs,
    required int timelineSpanMs,
  }) {
    final scale = sourceSpanMs <= 0 ? 1.0 : timelineSpanMs / sourceSpanMs;
    return [
      for (final cue in cues)
        CaptionCue(
          startMs: timelineStartMs + (cue.startMs * scale).round(),
          endMs: timelineStartMs + (cue.endMs * scale).round(),
          text: cue.text,
          words: [
            for (final word in cue.words)
              word.shifted(deltaMs: timelineStartMs, scale: scale),
          ],
        ),
    ];
  }

  /// Splits [clipId] into speech-only pieces, dropping the silent gaps.
  ///
  /// [noiseDb] is the loudness floor and [minSilenceMs] the shortest pause that
  /// counts as silence. Returns how many pieces replaced the original clip.
  Future<({int pieceCount, String? errorMessage})> aiCutSilence({
    required String projectId,
    required String clipId,
    double noiseDb = -32,
    int minSilenceMs = 600,
    int silencePaddingMs = 120,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message):
        return (pieceCount: 0, errorMessage: message);
      case Success(:final data):
        project = data;
    }

    final index = project.videoClips.indexWhere((c) => c.id == clipId);
    if (index < 0) {
      return (pieceCount: 0, errorMessage: 'Select a video clip first.');
    }
    final clip = project.videoClips[index];
    if (clip.reversed) {
      return (
        pieceCount: 0,
        errorMessage: 'Turn off Reverse before running AI Cut.',
      );
    }

    final silences = await detectSilence(
      sourcePath: clip.sourcePath,
      fromMs: clip.trimStartMs,
      toMs: clip.effectiveTrimEndMs,
      noiseDb: noiseDb,
      minSilenceMs: minSilenceMs,
    );
    if (silences.isEmpty) {
      return (pieceCount: 0, errorMessage: 'No silence found in this clip.');
    }

    final speech = speechRangesFromSilence(
      silences: silences,
      fromMs: clip.trimStartMs,
      toMs: clip.effectiveTrimEndMs,
      minSegmentMs: kMinTrimDurationMs,
      paddingMs: silencePaddingMs,
    );
    if (speech.isEmpty) {
      return (
        pieceCount: 0,
        errorMessage: 'This clip is almost entirely silent.',
      );
    }
    if (speech.length == 1 &&
        speech.first.startMs <= clip.trimStartMs &&
        speech.first.endMs >= clip.effectiveTrimEndMs) {
      return (pieceCount: 0, errorMessage: 'No silence found in this clip.');
    }

    // Silence-removed cuts are hard jump cuts by default — a short dissolve
    // between consecutive pieces reads as an intentional edit instead of a
    // stutter. Clamped again at export time against each piece's real
    // duration, so very short speech segments just get a shorter fade.
    const aiCutTransitionMs = 220;
    final pieces = <VideoClip>[
      for (var i = 0; i < speech.length; i++)
        clip.copyWith(
          id: i == 0 ? clip.id : VideoClip.newId(),
          trimStartMs: speech[i].startMs,
          trimEndMs: speech[i].endMs,
          clearReversedCachePath: true,
          // Only the pieces we're joining get the new dissolve; the last
          // piece keeps whatever transition the original clip already had
          // into the *next* clip on the timeline.
          transitionType:
              i < speech.length - 1 ? ClipTransitionType.dissolve : null,
          transitionDurationMs:
              i < speech.length - 1 ? aiCutTransitionMs : null,
        ),
    ];

    final clips = [...project.videoClips]
      ..removeAt(index)
      ..insertAll(index, pieces);

    final saveResult = await _persist(
      projectId,
      project.copyWith(videoClips: recalculateTimelinePositions(clips)),
    );
    switch (saveResult) {
      case Failure(:final message):
        return (pieceCount: 0, errorMessage: message);
      case Success():
        ref.invalidate(editorProjectProvider(projectId));
        ref.read(selectedClipIndexProvider(projectId).notifier).state = index;
        return (pieceCount: pieces.length, errorMessage: null);
    }
  }

  /// Detects scene changes inside the selected clip's trimmed range and
  /// splits it into one piece per scene — every frame is kept (unlike
  /// [aiCutSilence], which removes the silent parts); this just inserts
  /// the cut points so each scene can be trimmed/transitioned separately.
  /// Returns how many pieces replaced the original clip.
  Future<({int pieceCount, String? errorMessage})> sceneCutSplit({
    required String projectId,
    required String clipId,
    double threshold = 0.4,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message):
        return (pieceCount: 0, errorMessage: message);
      case Success(:final data):
        project = data;
    }

    final index = project.videoClips.indexWhere((c) => c.id == clipId);
    if (index < 0) {
      return (pieceCount: 0, errorMessage: 'Select a video clip first.');
    }
    final clip = project.videoClips[index];
    if (clip.reversed) {
      return (
        pieceCount: 0,
        errorMessage: 'Turn off Reverse before running Scene Cut.',
      );
    }

    final cuts = await detectSceneChanges(
      sourcePath: clip.sourcePath,
      fromMs: clip.trimStartMs,
      toMs: clip.effectiveTrimEndMs,
      threshold: threshold,
    );
    if (cuts.isEmpty) {
      return (
        pieceCount: 0,
        errorMessage: 'No scene changes detected in this clip.',
      );
    }

    final boundaries = [clip.trimStartMs, ...cuts, clip.effectiveTrimEndMs];
    final pieces = <VideoClip>[
      for (var i = 0; i < boundaries.length - 1; i++)
        clip.copyWith(
          id: i == 0 ? clip.id : VideoClip.newId(),
          trimStartMs: boundaries[i],
          trimEndMs: boundaries[i + 1],
          clearReversedCachePath: true,
        ),
    ];

    final clips = [...project.videoClips]
      ..removeAt(index)
      ..insertAll(index, pieces);

    final saveResult = await _persist(
      projectId,
      project.copyWith(videoClips: recalculateTimelinePositions(clips)),
    );
    switch (saveResult) {
      case Failure(:final message):
        return (pieceCount: 0, errorMessage: message);
      case Success():
        ref.invalidate(editorProjectProvider(projectId));
        ref.read(selectedClipIndexProvider(projectId).notifier).state = index;
        return (pieceCount: pieces.length, errorMessage: null);
    }
  }

  /// Detects rough audio volume-peak positions ("beats") in the selected
  /// clip and splits it at each one — same piece-construction approach as
  /// [sceneCutSplit], just a different detector. Not true musical
  /// beat-tracking (see beat_detect.dart), just a proxy for landing cuts on
  /// a loud moment instead of mid-silence.
  Future<({int pieceCount, String? errorMessage})> beatSyncSplit({
    required String projectId,
    required String clipId,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message):
        return (pieceCount: 0, errorMessage: message);
      case Success(:final data):
        project = data;
    }

    final index = project.videoClips.indexWhere((c) => c.id == clipId);
    if (index < 0) {
      return (pieceCount: 0, errorMessage: 'Select a video clip first.');
    }
    final clip = project.videoClips[index];
    if (clip.reversed) {
      return (
        pieceCount: 0,
        errorMessage: 'Turn off Reverse before running Beat Sync.',
      );
    }

    final analysis = detectBeats(
      sourcePath: clip.sourcePath,
      fromMs: clip.trimStartMs,
      toMs: clip.effectiveTrimEndMs,
    );
    if (analysis.isEmpty) {
      return (
        pieceCount: 0,
        errorMessage: 'No audio beats detected in this clip.',
      );
    }

    final boundaries = [
      clip.trimStartMs,
      ...analysis.beatMs,
      clip.effectiveTrimEndMs,
    ];
    final pieces = <VideoClip>[
      for (var i = 0; i < boundaries.length - 1; i++)
        clip.copyWith(
          id: i == 0 ? clip.id : VideoClip.newId(),
          trimStartMs: boundaries[i],
          trimEndMs: boundaries[i + 1],
          clearReversedCachePath: true,
        ),
    ];

    final clips = [...project.videoClips]
      ..removeAt(index)
      ..insertAll(index, pieces);

    final saveResult = await _persist(
      projectId,
      project.copyWith(videoClips: recalculateTimelinePositions(clips)),
    );
    switch (saveResult) {
      case Failure(:final message):
        return (pieceCount: 0, errorMessage: message);
      case Success():
        ref.invalidate(editorProjectProvider(projectId));
        ref.read(selectedClipIndexProvider(projectId).notifier).state = index;
        return (pieceCount: pieces.length, errorMessage: null);
    }
  }

  /// Ranks every clip on the timeline by a simple "interestingness" score
  /// (has a detected face? how many detected objects?) using one sampled
  /// frame per clip, then keeps only the top-scoring clips — in their
  /// original relative order, not re-sorted by score — up to
  /// [maxDurationMs] total, trimming the last kept clip if it would run
  /// over. Clips below the keep line are removed outright. Returns how
  /// many clips were kept.
  Future<({int keptCount, String? errorMessage})> buildHighlightReel({
    required String projectId,
    int maxDurationMs = 15000,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message):
        return (keptCount: 0, errorMessage: message);
      case Success(:final data):
        project = data;
    }

    final clips = project.videoClips;
    if (clips.length < 2) {
      return (
        keptCount: 0,
        errorMessage: 'Add at least 2 clips before building a highlight reel.',
      );
    }

    final captionHits = <int, int>{};
    for (final layer in project.textLayers) {
      if (!layer.isCaption) continue;
      final mid = layer.timelineStartMs + layer.visibleDurationMs ~/ 2;
      for (var i = 0; i < clips.length; i++) {
        final c = clips[i];
        final start = c.timelineStartMs;
        final end = start + c.visibleDurationMs;
        if (mid >= start && mid < end) {
          captionHits[i] = (captionHits[i] ?? 0) + 1;
        }
      }
    }

    final scores = <double>[];
    for (var i = 0; i < clips.length; i++) {
      final clip = clips[i];
      final sampleAtMs =
          clip.trimStartMs + (clip.effectiveTrimEndMs - clip.trimStartMs) ~/ 2;
      var score = 0.0;
      try {
        await ReframeFaceProcessor.detectFace(
          sourcePath: clip.sourcePath,
          sampleAtMs: sampleAtMs,
        );
        score += 2;
      } catch (_) {
        // No face found — no bonus, not an error.
      }
      // Semantic boost: captioned speech + mid-timeline energy + markers.
      score += (captionHits[i] ?? 0) * 1.5;
      score += clip.markers.length * 0.75;
      final dur = clip.visibleDurationMs;
      if (dur >= 1200 && dur <= 8000) score += 0.5;
      if (clip.filter.beauty > 0.2 || clip.filter.intensity > 0.7) {
        score += 0.25;
      }
      scores.add(score);
    }

    // Greedily keep clips in original order until the duration budget
    // runs out, preferring higher-scored clips first.
    final order = List<int>.generate(clips.length, (i) => i)
      ..sort((a, b) => scores[b].compareTo(scores[a]));
    final keepIndices = <int>{};
    var totalMs = 0;
    for (final i in order) {
      final duration = clips[i].effectiveTrimEndMs - clips[i].trimStartMs;
      if (totalMs + duration > maxDurationMs && keepIndices.isNotEmpty) continue;
      keepIndices.add(i);
      totalMs += duration;
      if (totalMs >= maxDurationMs) break;
    }
    if (keepIndices.length == clips.length) {
      return (
        keptCount: clips.length,
        errorMessage: 'Already under the highlight duration — nothing trimmed.',
      );
    }

    final kept = <VideoClip>[
      for (var i = 0; i < clips.length; i++)
        if (keepIndices.contains(i)) clips[i],
    ];

    final saveResult = await _persist(
      projectId,
      project.copyWith(videoClips: recalculateTimelinePositions(kept)),
    );
    switch (saveResult) {
      case Failure(:final message):
        return (keptCount: 0, errorMessage: message);
      case Success():
        ref.invalidate(editorProjectProvider(projectId));
        return (keptCount: kept.length, errorMessage: null);
    }
  }

  /// Persists a confirmed Canvas change (preset + content pan / zoom).
  Future<bool> updateCanvas({
    required String projectId,
    required ProjectCanvas canvas,
  }) {
    // Read + write run inside the save queue so an undo/redo issued right
    // after this call sees the history entry this edit pushes.
    return _enqueueEdit(projectId, () => _updateCanvasNow(projectId, canvas));
  }

  Future<bool> _updateCanvasNow(String projectId, ProjectCanvas canvas) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    switch (projectResult) {
      case Failure():
        return false;
      case Success(:final data):
        final saveResult =
            await _persistUnqueued(projectId, data.copyWith(canvas: canvas));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            ref.invalidate(projectsListProvider);
            return true;
          case Failure():
            return false;
        }
    }
  }

  /// Persists a confirmed Crop change on one clip.
  ///
  /// [extraRotationDegrees] is added to the clip's existing rotation, matching
  /// how the crop panel reports a relative turn rather than an absolute angle.
  Future<bool> updateClipCrop({
    required String projectId,
    required String clipId,
    required int cropZoom,
    required double cropOffsetX,
    required double cropOffsetY,
    required String cropAspectKey,
    int extraRotationDegrees = 0,
  }) {
    return _enqueueEdit(projectId, () async {
      final projectResult =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      switch (projectResult) {
        case Failure():
          return false;
        case Success(:final data):
          final index =
              data.videoClips.indexWhere((clip) => clip.id == clipId);
          if (index < 0) return false;
          final clips = [...data.videoClips];
          final clip = clips[index];
          clips[index] = clip.copyWith(
            cropZoom: cropZoom,
            cropOffsetX: cropOffsetX,
            cropOffsetY: cropOffsetY,
            cropAspectKey: cropAspectKey,
            rotation: (clip.rotation + extraRotationDegrees) % 360,
          );
          final saveResult = await _persistUnqueued(
            projectId,
            data.copyWith(videoClips: clips),
          );
          switch (saveResult) {
            case Success():
              ref.invalidate(editorProjectProvider(projectId));
              ref.invalidate(projectsListProvider);
              return true;
            case Failure():
              return false;
          }
      }
    });
  }

  /// Tail of the save queue — saves run strictly one after another so two
  /// overlapping edits can't interleave their history read and file write.
  Future<void> _saveTail = Future<void>.value();

  /// Waits for any in-flight project save to finish (used before export).
  Future<void> waitForPendingSaves() => _saveTail;

  int _defaultOverlayDurationMs(EditorProject project, int startMs) {
    final timelineEndMs = project.videoClips.fold<int>(0, (max, clip) {
      final end = clip.timelineStartMs + clip.visibleDurationMs;
      return end > max ? end : max;
    });
    final remaining = timelineEndMs - startMs;
    return remaining >= 500 ? remaining : 3000;
  }

  Future<Result<EditorProject>> _persist(
    String projectId,
    EditorProject updated, {
    bool recordHistory = true,
    bool keepTextMemory = false,
  }) {
    // The drag cache mirrors the text layers last written by a text edit.
    // Any other save (delete, duplicate, add, …) makes it stale, and a later
    // text drag would write the stale list back and resurrect removed layers.
    if (!keepTextMemory) _textLayersMemory.remove(projectId);
    return _enqueueSave(
      () => _persistUnqueued(projectId, updated, recordHistory: recordHistory),
    );
  }

  /// Serializes a read-mutate-persist edit onto [_saveTail] so rapid edits
  /// and undo/redo cannot race on stale snapshots or out-of-order history.
  Future<T> _enqueueEdit<T>(
    String projectId,
    Future<T> Function() body, {
    bool keepTextMemory = false,
  }) {
    if (!keepTextMemory) _textLayersMemory.remove(projectId);
    return _enqueueSave(body);
  }

  /// Runs [body] strictly after every previously queued save / undo / redo.
  Future<T> _enqueueSave<T>(Future<T> Function() body) {
    final run = _saveTail.then((_) => body());
    _saveTail = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  /// Records history (optional) and writes [updated]. Must only be called from
  /// inside [_enqueueSave]; calling [_persist] there would deadlock on the tail.
  Future<Result<EditorProject>> _persistUnqueued(
    String projectId,
    EditorProject updated, {
    bool recordHistory = true,
  }) async {
    if (recordHistory) {
      final existing =
          await ref.read(projectRepositoryProvider).getProject(projectId);
      if (existing case Success(:final data)) {
        ref.read(editorHistoryProvider(projectId).notifier).pushUndo(data);
      }
    }
    return ref.read(projectRepositoryProvider).saveProject(updated);
  }

  /// Reverts the last committed edit, serialized with [_saveTail] so an
  /// in-flight save cannot race ahead of the history pop or overwrite the
  /// restored snapshot.
  Future<bool> undo(String projectId) {
    final run = _saveTail.then((_) async {
      final history = ref.read(editorHistoryProvider(projectId));
      if (!history.canUndo) return false;

      final snapshot =
          ref.read(editorHistoryProvider(projectId).notifier).popUndo();
      if (snapshot == null) return false;

      // The drag cache holds the pre-undo text layers. Left in place, the next
      // text drag would write them back and silently resurrect the undone edit.
      _textLayersMemory.remove(projectId);

      final repo = ref.read(projectRepositoryProvider);
      final currentResult = await repo.getProject(projectId);
      if (currentResult case Success(:final data)) {
        ref.read(editorHistoryProvider(projectId).notifier).afterUndo(data);
      }

      final saveResult = await repo.saveProject(snapshot);
      switch (saveResult) {
        case Success():
          ref.invalidate(editorProjectProvider(projectId));
          ref.invalidate(projectsListProvider);
          return true;
        case Failure():
          return false;
      }
    });
    _saveTail = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  /// Re-applies the last undone edit, serialized with [_saveTail].
  Future<bool> redo(String projectId) {
    final run = _saveTail.then((_) async {
      final history = ref.read(editorHistoryProvider(projectId));
      if (!history.canRedo) return false;

      final snapshot =
          ref.read(editorHistoryProvider(projectId).notifier).popRedo();
      if (snapshot == null) return false;

      _textLayersMemory.remove(projectId);

      final repo = ref.read(projectRepositoryProvider);
      final currentResult = await repo.getProject(projectId);
      if (currentResult case Success(:final data)) {
        ref.read(editorHistoryProvider(projectId).notifier).afterRedo(data);
      }

      final saveResult = await repo.saveProject(snapshot);
      switch (saveResult) {
        case Success():
          ref.invalidate(editorProjectProvider(projectId));
          ref.invalidate(projectsListProvider);
          return true;
        case Failure():
          return false;
      }
    });
    _saveTail = run.then<void>((_) {}, onError: (_) {});
    return run;
  }
}
