// Riverpod wiring for export feature.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/ffmpeg_export_repository.dart';
import '../data/i_export_repository.dart';

/// Shared [IExportRepository] (FFmpeg V1).
final exportRepositoryProvider = Provider<IExportRepository>((ref) {
  return FfmpegExportRepository();
});
