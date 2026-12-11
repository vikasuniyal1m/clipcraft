// Apply one filter/enhance pass to many photos and save each to gallery.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:gal/gal.dart';

import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/filter_catalog.dart';
import '../models/photo_export_options.dart';
import '../models/photo_project.dart';
import '../utils/auto_enhance.dart';
import 'photo_exporter.dart';

/// Batch-edits [paths]: optional auto-enhance + shared [filter], then gallery.
Future<int> batchExportPhotos({
  required List<String> paths,
  ClipFilterState filter = ClipFilterState.identity,
  bool autoEnhance = true,
  PhotoExportOptions options = const PhotoExportOptions(
    format: PhotoExportFormat.jpg,
    jpgQuality: 90,
  ),
}) async {
  var saved = 0;
  final hasAccess = await Gal.hasAccess() || await Gal.requestAccess();
  if (!hasAccess) throw StateError('Gallery access denied');

  for (final path in paths) {
    if (!File(path).existsSync()) continue;
    var state = filter;
    if (autoEnhance) {
      try {
        final bytes = await File(path).readAsBytes();
        final codec = await ui.instantiateImageCodec(bytes);
        final frame = await codec.getNextFrame();
        final adj = await computeAutoEnhance(frame.image);
        frame.image.dispose();
        if (!adj.isNoOp) {
          state = state.copyWith(
            brightness: adj.brightness,
            contrast: adj.contrast,
            saturation: adj.saturation,
          );
        }
      } catch (_) {
        // Keep shared filter only.
      }
    }
    final project = PhotoProject(imagePath: path, filter: state);
    // Touch catalog so filter ids resolve.
    FilterCatalog.presetNameForId(state.filterId);
    final out = await exportPhotoProject(project, options: options);
    await Gal.putImage(out);
    saved++;
  }
  return saved;
}
