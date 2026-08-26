// Riverpod wiring for export feature.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/ffmpeg_export_repository.dart';
import '../data/i_export_repository.dart';
import '../data/pve_export_repository.dart';
import '../utils/pve_render_mapper.dart';

/// Shared [IExportRepository].
///
/// Android / iOS / macOS → [PveExportRepository]
/// Windows / Linux / other → [FfmpegExportRepository]
final exportRepositoryProvider = Provider<IExportRepository>((ref) {
  if (isPveExportSupported()) {
    return PveExportRepository();
  }
  return FfmpegExportRepository();
});

/// Which engine the current platform will use (`pve` or `ffmpeg`).
final exportEngineIdProvider = Provider<String>((ref) => exportEngineId());
