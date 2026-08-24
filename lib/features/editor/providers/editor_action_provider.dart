// Import and save actions for the video editor.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_result.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/widgets/custom_dialog.dart';
import '../../projects/models/audio_track.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/models/video_clip.dart';
import '../../projects/providers/projects_provider.dart';
import '../utils/featured_music_audio_factory.dart';
import '../utils/timeline_layout.dart';
import 'editor_provider.dart';

/// Editor mutations (import videos, future trim/export).
final editorActionProvider =
    AsyncNotifierProvider<EditorActionNotifier, void>(
  EditorActionNotifier.new,
);

/// Handles editor write operations.
class EditorActionNotifier extends AsyncNotifier<void> {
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
                'allow access so you can import clips.',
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
            await ref.read(projectRepositoryProvider).saveProject(updated);
        switch (saveResult) {
          case Success():
            state = const AsyncData(null);
            ref.invalidate(editorProjectProvider(projectId));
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

        final updatedClips = List<VideoClip>.from(data.videoClips);
        updatedClips[index] = clip.copyWith(
          trimStartMs: trimmed.startMs,
          trimEndMs: trimmed.endMs,
        );

        final saveResult = await ref.read(projectRepositoryProvider).saveProject(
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

        final saveResult = await ref.read(projectRepositoryProvider).saveProject(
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

  /// Imports music from the device into [projectId] (Audio → Music → Files).
  Future<bool> importMusic({required String projectId}) async {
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
        .read(musicImportRepositoryProvider)
        .importMusicFromDevice(
          projectId: projectId,
          existingTracks: project.audioTracks,
          timelineStartMs: 0,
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
        final fitted = _fitMusicToVideo(project, data);
        final updated = project.copyWith(
          audioTracks: [...project.audioTracks, fitted],
        );
        final saveResult =
            await ref.read(projectRepositoryProvider).saveProject(updated);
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

  /// Adds a Featured catalog song as a generated tone track (demo BGM).
  Future<bool> addFeaturedMusic({
    required String projectId,
    required String title,
    required int durationMs,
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

    try {
      final track = await FeaturedMusicAudioFactory.createToneTrack(
        projectId: projectId,
        title: title,
        durationMs: durationMs,
      );
      final fitted = _fitMusicToVideo(project, track);
      final updated = project.copyWith(
        audioTracks: [...project.audioTracks, fitted],
      );
      final saveResult =
          await ref.read(projectRepositoryProvider).saveProject(updated);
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

  /// Updates volume / denoise on an audio track.
  Future<bool> updateAudioTrack({
    required String projectId,
    required String trackId,
    double? volume,
    bool? denoise,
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
          state = AsyncError(
            const FailureException(
              message: 'Track not found.',
              code: 'NOT_FOUND',
            ),
            StackTrace.current,
          );
          return false;
        }
        final tracks = [...data.audioTracks];
        tracks[index] = tracks[index].copyWith(
          volume: volume,
          denoise: denoise,
        );
        final saveResult = await ref
            .read(projectRepositoryProvider)
            .saveProject(data.copyWith(audioTracks: tracks));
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
        final saveResult = await ref
            .read(projectRepositoryProvider)
            .saveProject(data.copyWith(audioTracks: remaining));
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

  AudioTrack _fitMusicToVideo(EditorProject project, AudioTrack track) {
    final videoMs = project.videoClips.fold<int>(
      0,
      (sum, clip) => sum + clip.visibleDurationMs,
    );
    if (videoMs <= 0 || track.visibleDurationMs <= videoMs) return track;
    return track.copyWith(trimEndMs: track.trimStartMs + videoMs);
  }
}
