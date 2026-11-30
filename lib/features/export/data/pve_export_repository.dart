// pro_video_editor export adapter — mobile/macOS native render path.

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pro_video_editor/pro_video_editor.dart' as pve;
import 'package:sentry_flutter/sentry_flutter.dart';

import '../../../core/api/api_result.dart';
import '../../projects/models/editor_project.dart';
import '../models/export_settings.dart';
import '../utils/export_cleanup.dart';
import '../utils/pve_render_mapper.dart';
import 'i_export_repository.dart';

/// Native PVE-backed export (Android / iOS / macOS).
///
/// Current scope: trim + concat + transitions + clip speed + crop/rotate +
/// color grade + blur FX + timeline audio mix (incl. speed/fade bake) +
/// stickers/GIF + text.
class PveExportRepository implements IExportRepository {
  String? _activeTaskId;
  StreamSubscription<pve.ProgressModel>? _progressSub;
  bool _cancelRequested = false;

  @override
  Future<void> cancelActiveExport() async {
    _cancelRequested = true;
    final id = _activeTaskId;
    if (id != null && id.isNotEmpty) {
      try {
        await pve.ProVideoEditor.instance.cancel(id);
      } catch (_) {}
    }
  }

  @override
  Future<Result<String>> exportProject({
    required EditorProject project,
    required ExportSettings settings,
    void Function(ExportProgress progress)? onProgress,
  }) async {
    if (!isPveExportSupported()) {
      return const Failure(
        message: 'Native export is not available on this platform.',
        code: 'PVE_UNSUPPORTED',
      );
    }

    if (project.videoClips.isEmpty) {
      return const Failure(
        message: 'Import at least one video before exporting.',
        code: 'NO_CLIPS',
      );
    }

    for (final clip in project.videoClips) {
      if (!File(clip.sourcePath).existsSync()) {
        return const Failure(
          message: 'A source video file is missing.',
          code: 'SOURCE_MISSING',
        );
      }
    }

    _cancelRequested = false;
    onProgress?.call(
      const ExportProgress(progress: 0.02, stage: 'Preparing native export…'),
    );

    final taskId =
        'pve_${project.id}_${DateTime.now().millisecondsSinceEpoch}';
    _activeTaskId = taskId;

    try {
      final workDir = await _createWorkDir(project.id);
      final outputPath = p.join(
        workDir.path,
        'export_${DateTime.now().millisecondsSinceEpoch}.mp4',
      );

      onProgress?.call(
        const ExportProgress(progress: 0.05, stage: 'Preparing audio…'),
      );

      // Probe source clip display dimensions so overlays are placed in PVE's
      // clip composition frame rather than the target export resolution.
      final (overlayW, overlayH) = await _probeOverlayFrame(project);

      final renderData = await buildPveRenderData(
        project: project,
        settings: settings,
        id: taskId,
        workDir: workDir,
        overlayWidth: overlayW,
        overlayHeight: overlayH,
      );

      await _progressSub?.cancel();
      _progressSub = pve.ProVideoEditor.instance
          .progressStreamById(taskId)
          .listen((event) {
        final value = event.progress.clamp(0.0, 1.0);
        onProgress?.call(
          ExportProgress(
            progress: 0.05 + (0.9 * value),
            stage: 'Rendering…',
          ),
        );
      });

      onProgress?.call(
        const ExportProgress(progress: 0.08, stage: 'Rendering with PVE…'),
      );

      await pve.ProVideoEditor.instance.renderVideoToFile(
        outputPath,
        renderData,
      );

      if (_cancelRequested) {
        return const Failure(message: 'Export cancelled.', code: 'CANCELLED');
      }

      if (!File(outputPath).existsSync()) {
        return const Failure(
          message: 'Native export did not produce a file.',
          code: 'PVE_NO_OUTPUT',
        );
      }

      onProgress?.call(
        const ExportProgress(progress: 1.0, stage: 'Export complete'),
      );
      return Success(outputPath);
    } on pve.RenderCanceledException {
      return const Failure(message: 'Export cancelled.', code: 'CANCELLED');
    } catch (error, stack) {
      if (_cancelRequested) {
        return const Failure(message: 'Export cancelled.', code: 'CANCELLED');
      }
      unawaited(Sentry.captureException(error, stackTrace: stack));
      return const Failure(
        message: 'Native export failed. Please try again.',
        code: 'PVE_FAILED',
      );
    } finally {
      await _progressSub?.cancel();
      _progressSub = null;
      _activeTaskId = null;
      _cancelRequested = false;
    }
  }

  /// Mirrors PVE's `LayerReferenceFrame.of(clipSizes)`: starts with the
  /// first clip's display resolution and updates whenever a later clip is
  /// wider or taller. Returns `(null, null)` if metadata cannot be read.
  Future<(int?, int?)> _probeOverlayFrame(EditorProject project) async {
    int? frameW;
    int? frameH;
    for (final clip in project.videoClips) {
      try {
        final meta = await pve.ProVideoEditor.instance.getMetadata(
          pve.EditorVideo.file(File(clip.exportSourcePath)),
        );
        final w = meta.resolution.width.round();
        final h = meta.resolution.height.round();
        if (w <= 0 || h <= 0) continue;
        if (frameW == null || frameH == null || w > frameW || h > frameH) {
          frameW = w;
          frameH = h;
        }
      } catch (_) {
        // Best-effort: fall back to export resolution if metadata fails.
      }
    }
    return (frameW, frameH);
  }

  Future<Directory> _createWorkDir(String projectId) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(
      p.join(
        docs.path,
        'editor_exports',
        projectId,
        'pve_${DateTime.now().millisecondsSinceEpoch}',
      ),
    );
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    unawaited(pruneOldExports(Directory(p.join(docs.path, 'editor_exports'))));
    return dir;
  }
}
