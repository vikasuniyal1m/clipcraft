// Export, save-to-gallery, and share actions.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/api/api_result.dart';
import '../../projects/models/editor_project.dart';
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

  /// Cancels active FFmpeg work.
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

    final result = await _repository.exportProject(
      project: project,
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
