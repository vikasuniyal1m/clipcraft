// Export, save-to-gallery, and share actions.

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/api/api_result.dart';
import '../../editor/providers/editor_action_provider.dart';
import '../../editor/utils/lottie_gif_baker.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/providers/projects_provider.dart';
import '../data/ffmpeg_export_repository.dart';
import '../data/i_export_repository.dart';
import '../models/export_settings.dart';
import '../../../core/constants/paid_feature_flags.dart';
import '../utils/c2pa_export.dart';
import '../utils/cloud_render.dart';
import '../utils/pve_render_mapper.dart';
import '../utils/srt_exporter.dart';
import 'export_provider.dart';

/// Export UI state: idle, running progress, completed path, or error.
sealed class ExportUiState {
  const ExportUiState();
}

/// No export running.
final class ExportUiIdle extends ExportUiState {
  const ExportUiIdle();
}

/// Export in progress.
final class ExportUiRunning extends ExportUiState {
  const ExportUiRunning({
    required this.progress,
    required this.stage,
  });

  final double progress;
  final String stage;
}

/// Export finished successfully.
final class ExportUiDone extends ExportUiState {
  const ExportUiDone({
    required this.outputPath,
    this.savedToGallery = false,
    this.galleryError,
  });

  final String outputPath;
  final bool savedToGallery;

  /// Set when the last gallery save failed; the file itself is still exported.
  final String? galleryError;
}

/// Export failed.
final class ExportUiError extends ExportUiState {
  const ExportUiError({required this.message, required this.code});

  final String message;
  final String code;
}

/// Manages export lifecycle separate from editor trim/import actions.
final exportActionProvider =
    NotifierProvider<ExportActionNotifier, ExportUiState>(
  ExportActionNotifier.new,
);

/// Runs FFmpeg export and post-export gallery/share helpers.
class ExportActionNotifier extends Notifier<ExportUiState> {
  @override
  ExportUiState build() => const ExportUiIdle();

  IExportRepository get _repository => ref.read(exportRepositoryProvider);

  /// Repo currently rendering (may be FFmpeg when a LUT forces that path).
  IExportRepository? _activeExport;

  /// Resets UI to idle.
  void reset() {
    state = const ExportUiIdle();
  }

  /// Set by [cancelExport]; checked after the Lottie bake and after each
  /// progress tick, so a cancel during the pre-render steps isn't lost.
  bool _userCancelled = false;

  /// Cancels active export work.
  Future<void> cancelExport() async {
    _userCancelled = true;
    await (_activeExport ?? _repository).cancelActiveExport();
    state = const ExportUiIdle();
  }

  /// Renders [projectId] to MP4 using [settings].
  Future<bool> exportProject({
    required String projectId,
    required ExportSettings settings,
  }) async {
    // Ensure any debounced sticker/text/filter save flushed on Export tap has
    // finished writing to disk before reading the project JSON.
    await ref.read(editorActionProvider.notifier).waitForPendingSaves();

    final projectResult =
        await ref.read(projectRepositoryProvider).getProject(projectId);
    late final EditorProject project;
    switch (projectResult) {
      case Failure(:final message, :final code):
        state = ExportUiError(message: message, code: code);
        return false;
      case Success(:final data):
        project = data;
    }

    _userCancelled = false;
    state = const ExportUiRunning(progress: 0, stage: 'Starting…');

    final bakedProject = await _bakeLottieStickers(project);
    if (_userCancelled) {
      state = const ExportUiIdle();
      return false;
    }

    // Route to FFmpeg whenever the project uses features PVE cannot render
    // faithfully so nothing is silently dropped on export.
    final repo = (isPveExportSupported() && projectNeedsFfmpegExport(bakedProject))
        ? FfmpegExportRepository()
        : _repository;
    _activeExport = repo;
    final result = await repo.exportProject(
      project: bakedProject,
      settings: settings,
      onProgress: (progress) {
        if (_userCancelled) return;
        state = ExportUiRunning(
          progress: progress.progress,
          stage: progress.stage,
        );
      },
    );
    _activeExport = null;
    if (_userCancelled) {
      state = const ExportUiIdle();
      return false;
    }

    switch (result) {
      case Failure(:final message, :final code):
        if (code == 'CANCELLED') {
          state = const ExportUiIdle();
        } else {
          state = ExportUiError(message: message, code: code);
        }
        return false;
      case Success(:final data):
        if (settings.exportSrt) {
          await writeSidecarSrt(
            videoPath: data,
            textLayers: bakedProject.textLayers,
          );
        }
        // Paid cloud path gated — local MP4 export never depends on these.
        if (kPaidCloudFeaturesEnabled && settings.c2paEnabled) {
          await writeC2paSidecar(
            videoPath: data,
            enabled: true,
            brandName: settings.watermarkText,
          );
        }
        if (kPaidCloudFeaturesEnabled && settings.preferCloudRender) {
          final ticket = CloudRenderClient.enqueue(
            projectId: projectId,
          );
          CloudRenderClient.failToLocal(ticket.id);
        }
        state = ExportUiDone(outputPath: data);
        await saveToGallery();
        return true;
    }
  }

  /// Album the exports are saved into in the device gallery.
  static const galleryAlbum = 'ClipCraft';

  static const _galleryChannel = MethodChannel('clipcraft/gallery');

  /// Opens the last saved export in the device's video player (Android).
  /// Returns false when the video could not be found or opened.
  Future<bool> openSavedVideo() async {
    final current = state;
    if (current is! ExportUiDone) return false;
    final name = current.outputPath.split(RegExp(r'[\\/]')).last;
    try {
      await _galleryChannel.invokeMethod<bool>('openVideo', {'name': name});
      return true;
    } catch (error, stack) {
      unawaited(Sentry.captureException(error, stackTrace: stack));
      return false;
    }
  }

  /// Replaces every Lottie sticker layer with a real baked animated GIF
  /// (cached per asset — see [LottieGifBaker]) so the video exporters,
  /// which composite stickers from an on-disk file, can render it exactly
  /// like any other GIF sticker. Export-only: never persisted back to the
  /// project, so the editor keeps using the live vector animation.
  Future<EditorProject> _bakeLottieStickers(EditorProject project) async {
    if (!project.stickerLayers.any((l) => l.isLottie)) return project;

    final baked = <StickerLayer>[];
    for (final layer in project.stickerLayers) {
      if (!layer.isLottie) {
        baked.add(layer);
        continue;
      }
      try {
        final gifPath = await LottieGifBaker.bakeAsset(layer.lottieAssetPath!);
        baked.add(
          StickerLayer(
            id: layer.id,
            stickerId: layer.stickerId,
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
            sourcePath: gifPath,
            isAnimated: true,
            inAnimation: layer.inAnimation,
            inAnimationDurationMs: layer.inAnimationDurationMs,
            outAnimation: layer.outAnimation,
            outAnimationDurationMs: layer.outAnimationDurationMs,
            loopAnimation: layer.loopAnimation,
            loopAnimationDurationMs: layer.loopAnimationDurationMs,
          ),
        );
      } catch (_) {
        // Baking failed (corrupt asset, encoder error) — fall back to the
        // original layer; the exporter's existing null-sourcePath skip
        // just omits it rather than failing the whole export.
        baked.add(layer);
      }
    }
    return project.copyWith(stickerLayers: baked);
  }

  /// Saves the last exported file to the device gallery.
  Future<bool> saveToGallery() async {
    final current = state;
    if (current is! ExportUiDone) return false;

    // Failures keep the exported file and the Save button, so the user can
    // retry without re-exporting.
    try {
      final hasAccess = await Gal.hasAccess(toAlbum: true);
      if (!hasAccess) {
        final granted = await Gal.requestAccess(toAlbum: true);
        if (!granted) {
          state = ExportUiDone(
            outputPath: current.outputPath,
            galleryError:
                'Gallery access is required. Allow Photos/Media access in Settings and try again.',
          );
          return false;
        }
      }
      await Gal.putVideo(current.outputPath, album: galleryAlbum);
      state = ExportUiDone(
        outputPath: current.outputPath,
        savedToGallery: true,
      );
      return true;
    } catch (error, stack) {
      unawaited(Sentry.captureException(error, stackTrace: stack));
      state = ExportUiDone(
        outputPath: current.outputPath,
        galleryError: 'Could not save to gallery: $error',
      );
      return false;
    }
  }

  /// Opens the system share sheet for the exported file.
  Future<bool> shareExport({String subject = 'Edited video'}) async {
    final current = state;
    if (current is! ExportUiDone) return false;

    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(current.outputPath)],
          subject: subject,
        ),
      );
      return true;
    } catch (_) {
      state = const ExportUiError(
        message: 'Could not open share sheet.',
        code: 'SHARE_FAILED',
      );
      return false;
    }
  }
}
