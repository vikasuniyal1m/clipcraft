// Export repository contract — renders project timeline to MP4.

import '../../../core/api/api_result.dart';
import '../../projects/models/editor_project.dart';
import '../models/export_settings.dart';

/// Renders [project] clips to a local MP4 file.
abstract class IExportRepository {
  /// Exports [project] using [settings].
  ///
  /// [onProgress] receives values from 0.0 to 1.0.
  /// Returns output file path on success.
  Future<Result<String>> exportProject({
    required EditorProject project,
    required ExportSettings settings,
    void Function(ExportProgress progress)? onProgress,
  });

  /// Cancels the active FFmpeg session, if any.
  Future<void> cancelActiveExport();
}
