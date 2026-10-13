// Export, save-to-gallery, and share actions.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/api/api_result.dart';
import '../../editor/utils/lottie_gif_baker.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/providers/projects_provider.dart';
import '../data/i_export_repository.dart';
import '../models/export_settings.dart';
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
  });

  final String outputPath;
  final bool savedToGallery;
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

  /// Resets UI to idle.
  void reset() {
    state = const ExportUiIdle();
  }

  /// Cancels active export work.
  Future<void> cancelExport() async {
    await _repository.cancelActiveExport();
    state = const ExportUiIdle();
  }

  /// Renders [projectId] to MP4 using [settings].
  Future<bool> exportProject({
    required String projectId,
    required ExportSettings settings,
  }) async {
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

    state = const ExportUiRunning(progress: 0, stage: 'Starting…');

    final bakedProject = await _bakeLottieStickers(project);

    final result = await _repository.exportProject(
      project: bakedProject,
      settings: settings,
      onProgress: (progress) {
        state = ExportUiRunning(
          progress: progress.progress,
          stage: progress.stage,
        );
      },
    );

    switch (result) {
      case Failure(:final message, :final code):
        if (code == 'CANCELLED') {
          state = const ExportUiIdle();
        } else {
          state = ExportUiError(message: message, code: code);
        }
        return false;
      case Success(:final data):
        state = ExportUiDone(outputPath: data);
        return true;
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

    try {
      final hasAccess = await Gal.hasAccess(toAlbum: true);
      if (!hasAccess) {
        final granted = await Gal.requestAccess(toAlbum: true);
        if (!granted) {
          state = const ExportUiError(
            message: 'Gallery access is required to save the video.',
            code: 'PERMISSION_DENIED',
          );
          return false;
        }
      }
      await Gal.putVideo(current.outputPath);
      state = ExportUiDone(
        outputPath: current.outputPath,
        savedToGallery: true,
      );
      return true;
    } catch (_) {
      state = const ExportUiError(
        message: 'Could not save video to gallery.',
        code: 'GALLERY_SAVE_FAILED',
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
