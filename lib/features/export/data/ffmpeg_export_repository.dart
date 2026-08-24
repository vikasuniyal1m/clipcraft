// FFmpeg export adapter — trim, scale, concat clips to MP4.

import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:ffmpeg_kit_flutter_new/statistics.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/api/api_result.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/models/video_clip.dart';
import '../models/export_settings.dart';
import 'i_export_repository.dart';

/// FFmpeg-backed export implementation (V1 engine from blueprint).
class FfmpegExportRepository implements IExportRepository {
  FFmpegSession? _activeSession;
  bool _cancelRequested = false;

  @override
  Future<void> cancelActiveExport() async {
    _cancelRequested = true;
    final session = _activeSession;
    if (session != null) {
      await session.cancel();
    }
    await FFmpegKit.cancel();
  }

  @override
  Future<Result<String>> exportProject({
    required EditorProject project,
    required ExportSettings settings,
    void Function(ExportProgress progress)? onProgress,
  }) async {
    if (project.videoClips.isEmpty) {
      return const Failure(
        message: 'Import at least one video before exporting.',
        code: 'NO_CLIPS',
      );
    }

    _cancelRequested = false;
    onProgress?.call(
      const ExportProgress(progress: 0.02, stage: 'Preparing export…'),
    );

    try {
      final workDir = await _createWorkDir(project.id);
      final (outW, outH) = settings.resolution.outputSize(project.canvas);
      final filter = _buildScalePadFilter(outW, outH);

      final segmentPaths = <String>[];
      final clipCount = project.videoClips.length;

      for (var i = 0; i < clipCount; i++) {
        if (_cancelRequested) {
          return const Failure(
            message: 'Export cancelled.',
            code: 'CANCELLED',
          );
        }

        final clip = project.videoClips[i];
        final segmentPath = p.join(workDir.path, 'segment_$i.mp4');
        onProgress?.call(
          ExportProgress(
            progress: 0.05 + (0.7 * i / clipCount),
            stage: 'Processing clip ${i + 1} of $clipCount…',
          ),
        );

        final segmentResult = await _renderClipSegment(
          clip: clip,
          outputPath: segmentPath,
          filter: filter,
          fps: settings.fps,
          onProgress: (local) {
            final base = 0.05 + (0.7 * (i + local) / clipCount);
            onProgress?.call(
              ExportProgress(
                progress: base.clamp(0.0, 0.85),
                stage: 'Processing clip ${i + 1} of $clipCount…',
              ),
            );
          },
        );

        switch (segmentResult) {
          case Failure(:final message, :final code):
            return Failure(message: message, code: code);
          case Success(:final data):
            segmentPaths.add(data);
        }
      }

      onProgress?.call(
        const ExportProgress(progress: 0.88, stage: 'Merging clips…'),
      );

      final outputPath = p.join(
        workDir.path,
        'export_${DateTime.now().millisecondsSinceEpoch}.mp4',
      );

      final mergeResult = await _mergeSegments(
        segmentPaths: segmentPaths,
        outputPath: outputPath,
      );

      switch (mergeResult) {
        case Failure(:final message, :final code):
          return Failure(message: message, code: code);
        case Success():
          onProgress?.call(
            const ExportProgress(progress: 1, stage: 'Export complete'),
          );
          return Success(outputPath);
      }
    } catch (_) {
      return const Failure(
        message: 'Export failed. Please try again.',
        code: 'EXPORT_FAILED',
      );
    } finally {
      _activeSession = null;
      _cancelRequested = false;
    }
  }

  Future<Result<String>> _renderClipSegment({
    required VideoClip clip,
    required String outputPath,
    required String filter,
    required int fps,
    void Function(double localProgress)? onProgress,
  }) async {
    final input = clip.sourcePath;
    if (!File(input).existsSync()) {
      return const Failure(
        message: 'A source video file is missing.',
        code: 'SOURCE_MISSING',
      );
    }

    final startSec = _seconds(clip.trimStartMs);
    final durationSec = _seconds(clip.visibleDurationMs);
    final command = [
      '-y',
      '-ss',
      startSec,
      '-i',
      _quote(input),
      '-t',
      durationSec,
      '-vf',
      filter,
      '-r',
      '$fps',
      '-c:v',
      'libx264',
      '-preset',
      'veryfast',
      '-crf',
      '23',
      '-c:a',
      'aac',
      '-b:a',
      '128k',
      '-movflags',
      '+faststart',
      _quote(outputPath),
    ].join(' ');

    switch (await _runFfmpeg(
      command: command,
      expectedDurationMs: clip.visibleDurationMs,
      onProgress: onProgress,
    )) {
      case Failure(:final message, :final code):
        return Failure(message: message, code: code);
      case Success():
        break;
    }
    if (!File(outputPath).existsSync()) {
      return const Failure(
        message: 'Could not render a clip segment.',
        code: 'SEGMENT_FAILED',
      );
    }
    return Success(outputPath);
  }

  Future<Result<void>> _mergeSegments({
    required List<String> segmentPaths,
    required String outputPath,
  }) async {
    if (segmentPaths.length == 1) {
      await File(segmentPaths.first).copy(outputPath);
      return const Success<void>(null);
    }

    final listFile = File(p.join(p.dirname(outputPath), 'concat_list.txt'));
    final buffer = StringBuffer();
    for (final segment in segmentPaths) {
      buffer.writeln("file '${segment.replaceAll("'", "'\\''")}'");
    }
    await listFile.writeAsString(buffer.toString());

    final command = [
      '-y',
      '-f',
      'concat',
      '-safe',
      '0',
      '-i',
      _quote(listFile.path),
      '-c',
      'copy',
      _quote(outputPath),
    ].join(' ');

    return _runFfmpeg(command: command);
  }

  Future<Result<void>> _runFfmpeg({
    required String command,
    int? expectedDurationMs,
    void Function(double localProgress)? onProgress,
  }) async {
    if (_cancelRequested) {
      return const Failure(message: 'Export cancelled.', code: 'CANCELLED');
    }

    final completer = Completer<Result<void>>();

    _activeSession = await FFmpegKit.executeAsync(
      command,
      (session) async {
        final returnCode = await session.getReturnCode();
        if (_cancelRequested) {
          if (!completer.isCompleted) {
            completer.complete(
              const Failure(message: 'Export cancelled.', code: 'CANCELLED'),
            );
          }
          return;
        }
        if (ReturnCode.isSuccess(returnCode)) {
          if (!completer.isCompleted) {
            completer.complete(const Success<void>(null));
          }
        } else if (!completer.isCompleted) {
          completer.complete(
            const Failure(
              message: 'Export failed. Please try again.',
              code: 'FFMPEG_FAILED',
            ),
          );
        }
      },
      null,
      expectedDurationMs == null
          ? null
          : (Statistics statistics) {
              final time = statistics.getTime();
              if (time <= 0) return;
              final ratio = (time / expectedDurationMs).clamp(0.0, 1.0);
              onProgress?.call(ratio);
            },
    );

    return completer.future;
  }

  Future<Directory> _createWorkDir(String projectId) async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(
      p.join(
        docs.path,
        'editor_exports',
        projectId,
        '${DateTime.now().millisecondsSinceEpoch}',
      ),
    );
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _buildScalePadFilter(int width, int height) {
    return 'scale=$width:$height:force_original_aspect_ratio=decrease,'
        'pad=$width:$height:(ow-iw)/2:(oh-ih)/2:black';
  }

  String _seconds(int ms) => (ms / 1000).toStringAsFixed(3);

  String _quote(String path) {
    if (Platform.isWindows) {
      return '"${path.replaceAll('"', r'\"')}"';
    }
    return "'${path.replaceAll("'", r"'\''")}'";
  }
}
