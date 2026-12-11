// Import and save actions for the video editor.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import '../utils/caption_audio_bake.dart';
import '../utils/featured_music_audio_factory.dart';
import '../utils/freeze_frame_bake.dart';
import '../../export/utils/clip_crop_export_mapper.dart';
import '../ml/reframe_face_processor.dart';
import '../ml/video_privacy_blur_processor.dart';
import '../utils/beat_detect.dart';
import '../utils/reverse_clip_bake.dart';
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
  }) async {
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
        final index = data.videoClips.indexWhere((clip) => clip.id == clipId);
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

        final saveResult = await _persist(projectId, 
              data.copyWith(
                videoClips: recalculateTimelinePositions(updatedClips),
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
  }

  /// Duplicates [clipId] and inserts the copy after the original on the timeline.
  Future<bool> duplicateClip({
    required String projectId,
    required String clipId,
  }) async {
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
        final index = data.videoClips.indexWhere((clip) => clip.id == clipId);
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

        final saveResult = await _persist(projectId, 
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
  }

  /// Sets the transition from [clipId] into the following clip.
  Future<bool> applyClipTransition({
    required String projectId,
    required String clipId,
    String? transitionType,
    int transitionDurationMs = 500,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    switch (projectResult) {
      case Failure():
        return false;
      case Success(:final data):
        final index = data.videoClips.indexWhere((clip) => clip.id == clipId);
        if (index < 0 || index >= data.videoClips.length - 1) {
          return false;
        }

        final outgoing = data.videoClips[index];
        final incoming = data.videoClips[index + 1];
        final clear = transitionType == null ||
            transitionType == 'none';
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

        final saveResult =
            await _persist(projectId, 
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
  }

  /// Removes [clipId] from the project timeline.
  Future<bool> deleteClip({
    required String projectId,
    required String clipId,
  }) async {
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

        final saveResult = await _persist(projectId, 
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
  }

  /// Updates original video soundtrack mix (volume / mute / denoise / duck).
  Future<bool> updateOriginalAudio({
    required String projectId,
    double? volume,
    bool? muted,
    bool? denoise,
    bool? autoDuckMusic,
  }) async {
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
        final updated = data.copyWith(
          originalAudioVolume: nextVolume,
          originalAudioMuted: muted ?? data.originalAudioMuted,
          originalAudioDenoise: denoise ?? data.originalAudioDenoise,
          autoDuckMusic: autoDuckMusic ?? data.autoDuckMusic,
        );
        final saveResult =
            await _persist(projectId, updated);
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure():
            return false;
        }
    }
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
  }) async {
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
        final saveResult = await _persist(projectId, data.copyWith(audioTracks: tracks));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure():
            return false;
        }
    }
  }

  /// Updates volume / denoise / fade / speed / tone / loop on an audio track.
  Future<bool> updateAudioTrack({
    required String projectId,
    required String trackId,
    double? volume,
    bool? muted,
    bool? denoise,
    int? fadeInMs,
    int? fadeOutMs,
    double? speed,
    double? pitchSemitones,
    double? bassBoost,
    bool? loop,
    String? voiceEffect,
  }) async {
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
        final tracks = [...data.audioTracks];
        tracks[index] = current.copyWith(
          volume: nextVol,
          muted: muted,
          denoise: denoise,
          fadeInMs: nextFadeIn,
          fadeOutMs: nextFadeOut,
          speed: speed,
          pitchSemitones: pitchSemitones?.clamp(-12.0, 12.0).toDouble(),
          bassBoost: bassBoost?.clamp(0.0, 1.0).toDouble(),
          loop: loop,
          voiceEffect: voiceEffect,
        );
        final saveResult = await _persist(projectId, data.copyWith(audioTracks: tracks));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure():
            return false;
        }
    }
  }

  /// Removes an [AudioTrack] by [trackId].
  Future<bool> deleteAudioTrack({
    required String projectId,
    required String trackId,
  }) async {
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
        final saveResult = await _persist(projectId, data.copyWith(audioTracks: remaining));
        switch (saveResult) {
          case Success():
            state = const AsyncData(null);
            ref.invalidate(editorProjectProvider(projectId));
            if (ref.read(selectedAudioTrackIdProvider(projectId)) == trackId) {
              ref.read(selectedAudioTrackIdProvider(projectId).notifier).state =
                  remaining.isEmpty ? null : remaining.first.id;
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
  }

  /// Saves trim in/out for an audio clip, keeping the right edge aligned.
  Future<bool> applyAudioTrim({
    required String projectId,
    required String trackId,
    required int trimStartMs,
    required int trimEndMs,
    required int timelineStartMs,
  }) async {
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
        final saveResult = await _persist(projectId, data.copyWith(audioTracks: tracks));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure():
            return false;
        }
    }
  }

  /// Splits the selected audio clip at the playhead.
  Future<bool> splitAudioTrack({
    required String projectId,
    required String trackId,
    required int playheadTimelineMs,
  }) async {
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
        final saveResult = await _persist(projectId, data.copyWith(audioTracks: tracks));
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
  }

  /// Splits the selected video clip at the playhead.
  Future<bool> splitVideoClip({
    required String projectId,
    required String clipId,
    required int playheadTimelineMs,
  }) async {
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
            left = left.copyWith(reversed: false, clearReversedCachePath: true);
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
            right =
                right.copyWith(reversed: false, clearReversedCachePath: true);
          } else {
            right = right.copyWith(reversedCachePath: cache);
          }
        }
        final clips = [...data.videoClips];
        clips[index] = left;
        clips.insert(index + 1, right);
        final saveResult = await _persist(projectId,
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

    final sampleAtMs =
        clip.trimStartMs + (clip.effectiveTrimEndMs - clip.trimStartMs) ~/ 2;
    final ReframeFaceResult face;
    try {
      face = await ReframeFaceProcessor.detectFace(
        sourcePath: clip.sourcePath,
        sampleAtMs: sampleAtMs,
      );
    } on NoFaceDetectedException {
      return (
        success: false,
        errorMessage: 'No face detected in this clip.',
      );
    }

    final nextZoomSteps = clip.cropZoom == 0 ? 35 : clip.cropZoom;
    final nextZoom = 1.0 + (nextZoomSteps / 50.0) * 0.45;
    final offsetX = computeAutoReframeOffsetX(
      faceCenterXPx: face.faceCenterX,
      originalWidth: face.frameWidth.toDouble(),
      originalHeight: face.frameHeight.toDouble(),
      aspectRatio: aspectRatio,
      zoom: nextZoom,
    );

    final clips = [...project.videoClips];
    clips[index] = clip.copyWith(cropZoom: nextZoomSteps, cropOffsetX: offsetX);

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
  }) async {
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
        final saveResult = await _persist(projectId, 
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
  }

  /// Updates playback speed / curve on a video clip and reflows the timeline.
  Future<bool> updateVideoClipSpeed({
    required String projectId,
    required String clipId,
    double? speed,
    String? speedCurve,
    double? speedCurveMid,
  }) async {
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
        final clips = [...data.videoClips];
        clips[index] = current.copyWith(
          speed: nextSpeed,
          speedCurve: speedCurve,
          speedCurveMid: speedCurveMid,
        );
        final saveResult = await _persist(projectId, 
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
  }

  /// Toggles a clip between main lane (`0`) and B-roll overlay (`1`).
  Future<bool> toggleClipBrollLane({
    required String projectId,
    required String clipId,
  }) async {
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
          final mainCount =
              data.videoClips.where((c) => !c.isBroll).length;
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
        final saveResult = await _persist(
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
  }

  /// Updates static [VideoClip.opacity] (used when no keyframes / live draft).
  Future<bool> updateClipOpacity({
    required String projectId,
    required String clipId,
    required double opacity,
  }) async {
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
        final saveResult = await _persist(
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
  }

  /// Adds / replaces a transform keyframe at [localMs] within the clip.
  Future<bool> addClipKeyframe({
    required String projectId,
    required String clipId,
    required int localMs,
    double? opacity,
  }) async {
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
        final saveResult = await _persist(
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
  }

  /// Adds a chapter marker on [clipId] at [localMs] (relative to clip start).
  Future<bool> addClipMarker({
    required String projectId,
    required String clipId,
    required int localMs,
    String label = 'Mark',
  }) async {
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
        final saveResult = await _persist(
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
  }

  /// Persists filter / effect look without blocking the preview.
  Future<bool> updatePreviewLook({
    required String projectId,
    required PreviewLook look,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    switch (projectResult) {
      case Failure():
        return false;
      case Success(:final data):
        final saveResult = await _persist(projectId, data.copyWith(look: look));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure():
            return false;
        }
    }
  }

  /// Persists per-clip filter + color adjustments (autosave / confirm).
  Future<bool> updateClipFilterState({
    required String projectId,
    required String clipId,
    required ClipFilterState filter,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    switch (projectResult) {
      case Failure():
        return false;
      case Success(:final data):
        final index = data.videoClips.indexWhere((clip) => clip.id == clipId);
        if (index < 0) return false;
        final clips = [...data.videoClips];
        clips[index] = clips[index].copyWith(filter: filter);
        final saveResult = await _persist(projectId, 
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
  }

  /// Persists a clip's chroma key (background removal) settings.
  Future<bool> updateClipChromaKey({
    required String projectId,
    required String clipId,
    required ChromaKeyState chromaKey,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    switch (projectResult) {
      case Failure():
        return false;
      case Success(:final data):
        final index = data.videoClips.indexWhere((clip) => clip.id == clipId);
        if (index < 0) return false;
        final clips = [...data.videoClips];
        clips[index] = clips[index].copyWith(chromaKey: chromaKey);
        final saveResult = await _persist(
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
  }

  /// Persists per-clip green ↔ magenta tint.
  Future<bool> updateClipTint({
    required String projectId,
    required String clipId,
    required double tint,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    switch (projectResult) {
      case Failure():
        return false;
      case Success(:final data):
        final index = data.videoClips.indexWhere((clip) => clip.id == clipId);
        if (index < 0) return false;
        final clips = [...data.videoClips];
        final current = clips[index];
        clips[index] = current.copyWith(
          filter: current.filter.copyWith(tint: tint.clamp(-1.0, 1.0)),
        );
        final saveResult = await _persist(projectId, 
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
  }

  /// Duplicates an audio clip immediately after the original.
  Future<bool> duplicateAudioTrack({
    required String projectId,
    required String trackId,
  }) async {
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
        final saveResult = await _persist(projectId, data.copyWith(audioTracks: tracks));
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
      pitchSemitones: previous.pitchSemitones,
      bassBoost: previous.bassBoost,
      loop: previous.loop,
      lane: previous.lane,
    );
    final next = [...existing];
    next[index] = merged;
    return next;
  }

  /// Adds a text layer to the project at the current playhead position.
  Future<bool> addTextLayer({
    required String projectId,
    required String text,
    required int timelineStartMs,
    int? durationMs,
  }) async {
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
          overlayStack: pushOverlayToFront(data.resolvedOverlayStack, layer.id),
        );
        final saveResult =
            await _persist(projectId, updated);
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

  /// Updates a text layer's text content.
  Future<bool> updateTextLayer({
    required String projectId,
    required String layerId,
    required String text,
  }) async {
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
        final saveResult =
            await _persist(projectId, updated);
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
  }) async {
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
        final saveResult = await _persist(projectId, data.copyWith(textLayers: layers));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure():
            return false;
        }
    }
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
  }) async {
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
        final saveResult = await _persist(projectId, data.copyWith(textLayers: layers));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure():
            return false;
        }
    }
  }

  /// Updates a text layer's transform properties (position, scale, rotation).
  Future<bool> updateTextLayerTransform({
    required String projectId,
    required String layerId,
    double? x,
    double? y,
    double? scale,
    int? rotation,
  }) async {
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
        final saveResult = await _persist(projectId, data.copyWith(textLayers: layers));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure():
            return false;
        }
    }
  }

  /// Updates a text layer with a complete updated layer object.
  ///
  /// Writes are queued so dragging text A then text B cannot lose A's position.
  Future<bool> updateTextLayerComplete({
    required String projectId,
    required TextLayer layer,
  }) async {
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
          final base = mem != null
              ? data.copyWith(textLayers: mem)
              : data;
          return _persistTextLayer(
            projectId: projectId,
            project: base,
            layer: layer,
          );
      }
    }
    return _persistTextLayer(
      projectId: projectId,
      project: data,
      layer: layer,
    );
  }

  Future<bool> _persistTextLayer({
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
    final saveResult = await _persist(
      projectId,
      project.copyWith(textLayers: layers),
      keepTextMemory: true,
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
  }) async {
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
        final saveResult = await _persist(projectId, data.copyWith(
          textLayers: remaining,
          overlayStack: removeOverlayId(data.resolvedOverlayStack, layerId),
        ));
        switch (saveResult) {
          case Success():
            state = const AsyncData(null);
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
  }

  /// Duplicates a text layer immediately after the original.
  Future<bool> duplicateTextLayer({
    required String projectId,
    required String layerId,
  }) async {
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
        final saveResult = await _persist(projectId, data.copyWith(
          textLayers: layers,
          overlayStack: pushOverlayToFront(data.resolvedOverlayStack, copy.id),
        ));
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
  }

  /// Applies trim in/out for a text layer.
  Future<bool> applyTextTrim({
    required String projectId,
    required String layerId,
    required int trimStartMs,
    required int trimEndMs,
  }) async {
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
        final clampedEnd = trimEndMs.clamp(clampedStart + 100, layer.durationMs);
        
        final layers = [...data.textLayers];
        layers[index] = layer.copyWith(
          trimStartMs: clampedStart,
          trimEndMs: clampedEnd,
        );
        final saveResult = await _persist(projectId, data.copyWith(textLayers: layers));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure():
            return false;
        }
    }
  }

  /// Moves a text layer on the timeline.
  Future<bool> moveTextLayer({
    required String projectId,
    required String layerId,
    required int timelineStartMs,
  }) async {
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
        final saveResult = await _persist(projectId, data.copyWith(textLayers: layers));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure():
            return false;
        }
    }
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
  }) async {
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
          final saveResult =
              await _persist(projectId, 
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
  }

  /// Updates PIP position / scale / mute / timing.
  Future<bool> updatePipLayer({
    required String projectId,
    required PipLayer layer,
  }) async {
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
        final saveResult = await _persist(projectId, data.copyWith(pipLayers: layers));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure():
            return false;
        }
    }
  }

  /// Adds a sticker layer to the project at the current playhead position.
  Future<bool> addStickerLayer({
    required String projectId,
    required String stickerId,
    required int timelineStartMs,
    int? durationMs,
  }) async {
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
        final stickerResult =
            await ref.read(stickerRepositoryProvider).getStickerById(stickerId);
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
          overlayStack: pushOverlayToFront(data.resolvedOverlayStack, layer.id),
        );
        final saveResult =
            await _persist(projectId, updated);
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

  /// Replaces the sticker asset on an existing layer (keeps transform/timing).
  Future<bool> replaceStickerLayerContent({
    required String projectId,
    required String layerId,
    required String stickerId,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    switch (projectResult) {
      case Failure():
        return false;
      case Success(:final data):
        final index = data.stickerLayers.indexWhere((l) => l.id == layerId);
        if (index < 0) return false;
        final stickerResult =
            await ref.read(stickerRepositoryProvider).getStickerById(stickerId);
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
        final saveResult = await _persist(projectId, data.copyWith(stickerLayers: layers));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            final live = ref.read(liveStickerTimelineLayerProvider);
            if (live?.id == layerId) {
              ref.read(liveStickerTimelineLayerProvider.notifier).state = null;
            }
            return true;
          case Failure():
            return false;
        }
    }
  }

  /// Deletes a sticker layer from the project, canvas, and timeline.
  Future<bool> deleteStickerLayer({
    required String projectId,
    required String layerId,
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    switch (projectResult) {
      case Failure():
        return false;
      case Success(:final data):
        final remaining =
            data.stickerLayers.where((l) => l.id != layerId).toList();
        if (remaining.length == data.stickerLayers.length) return false;
        final saveResult = await _persist(projectId, data.copyWith(
          stickerLayers: remaining,
          overlayStack: removeOverlayId(data.resolvedOverlayStack, layerId),
        ));
        switch (saveResult) {
          case Success():
            state = const AsyncData(null);
            ref.invalidate(editorProjectProvider(projectId));
            if (ref.read(selectedStickerLayerIdProvider(projectId)) == layerId) {
              ref.read(selectedStickerLayerIdProvider(projectId).notifier).state =
                  null;
            }
            final live = ref.read(liveStickerTimelineLayerProvider);
            if (live?.id == layerId) {
              ref.read(liveStickerTimelineLayerProvider.notifier).state = null;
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
  }

  /// Duplicates a sticker layer, preserving source, transform, duration, and opacity.
  Future<bool> duplicateStickerLayer({
    required String projectId,
    required String layerId,
  }) async {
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
        final saveResult = await _persist(projectId, data.copyWith(
          stickerLayers: layers,
          overlayStack: pushOverlayToFront(data.resolvedOverlayStack, copy.id),
        ));
        switch (saveResult) {
          case Success():
            state = const AsyncData(null);
            ref.invalidate(editorProjectProvider(projectId));
            ref.read(selectedStickerLayerIdProvider(projectId).notifier).state =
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
  }

  /// Reorders a sticker (or other overlay) on the shared overlay stack.
  Future<bool> reorderOverlay({
    required String projectId,
    required String overlayId,
    required OverlayOrderOp op,
  }) async {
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
        final saveResult = await _persist(projectId, data.copyWith(overlayStack: next));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure():
            return false;
        }
    }
  }

  /// Moves a sticker layer to a new timeline position.
  Future<bool> moveStickerLayer({
    required String projectId,
    required String layerId,
    required int timelineStartMs,
  }) async {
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
        final maxStart =
            projectMs > 0 ? projectMs - visible : null;
        final clampedStart = clampStickerTimelineStartMs(
          timelineStartMs,
          maxStartMs: maxStart,
        );
        final updated = layer.copyWith(timelineStartMs: clampedStart);
        final layers = [...data.stickerLayers];
        layers[index] = updated;
        
        final saveResult = await _persist(projectId, data.copyWith(stickerLayers: layers));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure():
            return false;
        }
    }
  }

  /// Applies start/end duration for a sticker clip.
  Future<bool> applyStickerTrim({
    required String projectId,
    required String layerId,
    required int timelineStartMs,
    required int trimStartMs,
    required int trimEndMs,
    required int durationMs,
  }) async {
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
        var nextTrimEnd = trimEndMs.clamp(nextTrimStart + minVisible, nextDuration);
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
        final saveResult = await _persist(projectId, data.copyWith(stickerLayers: layers));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure():
            return false;
        }
    }
  }

  /// Updates a sticker layer's properties.
  Future<bool> updateStickerLayer({
    required String projectId,
    required StickerLayer layer,
  }) async {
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
        
        final saveResult = await _persist(projectId, data.copyWith(stickerLayers: layers));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            return true;
          case Failure():
            return false;
        }
    }
  }

  /// Splits a text layer at the playhead position.
  Future<bool> splitTextLayer({
    required String projectId,
    required String layerId,
    required int playheadTimelineMs,
  }) async {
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
        
        final saveResult = await _persist(projectId, data.copyWith(
          textLayers: layers,
          overlayStack: pushOverlayToFront(data.resolvedOverlayStack, right.id),
        ));
        switch (saveResult) {
          case Success():
            ref.invalidate(editorProjectProvider(projectId));
            ref.read(selectedTextLayerIdProvider(projectId).notifier).state = right.id;
            return true;
          case Failure():
            return false;
        }
    }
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
    final layers = [
      ...project.textLayers.where((layer) => !layer.isCaption),
      ...normalized.map((cue) => captionCueToTextLayer(cue, style: style)),
    ];
    final saveResult =
        await _persist(projectId, project.copyWith(textLayers: layers));
    switch (saveResult) {
      case Failure(:final message):
        return (
          captionCount: 0,
          errorMessage: message,
          warningMessage: null,
        );
      case Success():
        _textLayersMemory[projectId] = layers;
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
  }) async {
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
              // Keep id and timing; swap only the look.
              captionCueToTextLayer(
                CaptionCue(
                  startMs: layer.timelineStartMs,
                  endMs: layer.timelineStartMs + layer.durationMs,
                  text: layer.text,
                  words: layer.words,
                ),
                style: style,
              ).copyWith(id: layer.id, words: layer.words),
        ];
        final saveResult =
            await _persist(projectId, data.copyWith(textLayers: layers));
        switch (saveResult) {
          case Failure():
            return false;
          case Success():
            _textLayersMemory[projectId] = layers;
            ref.invalidate(editorProjectProvider(projectId));
            return true;
        }
    }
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
  Future<int> clearCaptions(String projectId) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    switch (projectResult) {
      case Failure():
        return 0;
      case Success(:final data):
        final layers =
            data.textLayers.where((layer) => !layer.isCaption).toList();
        final removed = data.textLayers.length - layers.length;
        if (removed == 0) return 0;

        final saveResult =
            await _persist(projectId, data.copyWith(textLayers: layers));
        switch (saveResult) {
          case Failure():
            return 0;
          case Success():
            _textLayersMemory[projectId] = layers;
            ref.read(selectedTextLayerIdProvider(projectId).notifier).state =
                null;
            ref.invalidate(editorProjectProvider(projectId));
            return removed;
        }
    }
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

    final scores = <double>[];
    for (final clip in clips) {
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
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    switch (projectResult) {
      case Failure():
        return false;
      case Success(:final data):
        final saveResult =
            await _persist(projectId, data.copyWith(canvas: canvas));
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
  }) async {
    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    switch (projectResult) {
      case Failure():
        return false;
      case Success(:final data):
        final index = data.videoClips.indexWhere((clip) => clip.id == clipId);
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
        final saveResult =
            await _persist(projectId, data.copyWith(videoClips: clips));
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

    final run = _saveTail.then((_) async {
      if (recordHistory) {
        final existing =
            await ref.read(projectRepositoryProvider).getProject(projectId);
        if (existing case Success(:final data)) {
          ref.read(editorHistoryProvider(projectId).notifier).pushUndo(data);
        }
      }
      return ref.read(projectRepositoryProvider).saveProject(updated);
    });
    _saveTail = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  /// Reverts the last committed edit.
  Future<bool> undo(String projectId) async {
    final history = ref.read(editorHistoryProvider(projectId));
    if (!history.canUndo) return false;

    final snapshot =
        ref.read(editorHistoryProvider(projectId).notifier).popUndo();
    if (snapshot == null) return false;

    // The drag cache holds the pre-undo text layers. Left in place, the next
    // text drag would write them back and silently resurrect the undone edit.
    _textLayersMemory.remove(projectId);

    final currentResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    if (currentResult case Success(:final data)) {
      ref.read(editorHistoryProvider(projectId).notifier).afterUndo(data);
    }

    final saveResult =
        await _persist(projectId, snapshot, recordHistory: false);
    switch (saveResult) {
      case Success():
        ref.invalidate(editorProjectProvider(projectId));
        ref.invalidate(projectsListProvider);
        return true;
      case Failure():
        return false;
    }
  }

  /// Re-applies the last undone edit.
  Future<bool> redo(String projectId) async {
    final history = ref.read(editorHistoryProvider(projectId));
    if (!history.canRedo) return false;

    final snapshot =
        ref.read(editorHistoryProvider(projectId).notifier).popRedo();
    if (snapshot == null) return false;

    _textLayersMemory.remove(projectId);

    final currentResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    if (currentResult case Success(:final data)) {
      ref.read(editorHistoryProvider(projectId).notifier).afterRedo(data);
    }

    final saveResult =
        await _persist(projectId, snapshot, recordHistory: false);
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
