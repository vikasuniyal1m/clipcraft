// Centralized cache directory helpers and startup/lifecycle temp-cache cleanup.

import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../features/export/utils/export_cleanup.dart';

/// Filename prefixes written to [getTemporaryDirectory] by image/video
/// processors and exporters that are safe to evict after [maxAge].
const _ephemeralTempPrefixes = <String>[
  'clipkit_cutout_',
  'clipkit_facebeauty_',
  'clipkit_erase_',
  'clipkit_photo_',
  'clipkit_outpaint_',
  'clipkit_sky_',
  'clipkit_style_',
  'clipkit_pose_',
  'clipkit_obj_',
  'clipkit_collage_',
  'clipkit_freestyle_',
  'clipkit_stitch_',
  'clipkit_reel_',
  'wf_',
];

/// Subdirectories under [getTemporaryDirectory] safe to prune when stale.
const _ephemeralTempDirs = <String>[
  'clipkit_preview_fx',
];

/// Returns `<cache>/editor_exports` (excluded from iCloud/OS backups).
Future<Directory> editorExportsRootDirectory() async {
  final cache = await getApplicationCacheDirectory();
  final dir = Directory(p.join(cache.path, 'editor_exports'));
  if (!dir.existsSync()) {
    await dir.create(recursive: true);
  }
  return dir;
}

/// Returns `<cache>/<folderName>/<projectId>` (excluded from OS backups).
Future<Directory> editorProjectCacheDirectory(
  String folderName,
  String projectId,
) async {
  final cache = await getApplicationCacheDirectory();
  final dir = Directory(p.join(cache.path, folderName, projectId));
  if (!dir.existsSync()) {
    await dir.create(recursive: true);
  }
  return dir;
}

/// Prunes stale exports and temporary processor artifacts across cache/temp
/// directories. Best-effort: never throws and safe to call unawaited at startup.
Future<void> pruneAppTempCaches({
  Duration maxAge = const Duration(hours: 24),
  Directory? cacheDirOverride,
  Directory? tempDirOverride,
  Directory? legacyDocsDirOverride,
}) async {
  try {
    final cacheDir = cacheDirOverride ?? await getApplicationCacheDirectory();
    await pruneOldExports(
      Directory(p.join(cacheDir.path, 'editor_exports')),
      maxAge: maxAge,
    );
    await _pruneStaleChildren(
      Directory(p.join(cacheDir.path, 'editor_stt')),
      maxAge: maxAge,
    );
    await _pruneStaleChildren(
      Directory(p.join(cacheDir.path, 'editor_slowmo')),
      maxAge: maxAge,
    );
    await _pruneStaleChildren(
      Directory(p.join(cacheDir.path, 'editor_stabilize')),
      maxAge: maxAge,
    );
  } catch (_) {}

  // Clean up legacy export folders that older versions wrote into Documents.
  try {
    final docsDir =
        legacyDocsDirOverride ?? await getApplicationDocumentsDirectory();
    await pruneOldExports(
      Directory(p.join(docsDir.path, 'editor_exports')),
      maxAge: maxAge,
    );
  } catch (_) {}

  try {
    final tempDir = tempDirOverride ?? await getTemporaryDirectory();
    await _pruneEphemeralTempFiles(tempDir, maxAge: maxAge);
  } catch (_) {}
}

Future<void> _pruneStaleChildren(
  Directory root, {
  required Duration maxAge,
}) async {
  if (!root.existsSync()) return;
  final cutoff = DateTime.now().subtract(maxAge);
  await for (final entity in root.list()) {
    try {
      if (newestModifiedRecursive(entity).isBefore(cutoff)) {
        await entity.delete(recursive: true);
      }
    } catch (_) {}
  }
}

Future<void> _pruneEphemeralTempFiles(
  Directory tempDir, {
  required Duration maxAge,
}) async {
  if (!tempDir.existsSync()) return;
  final cutoff = DateTime.now().subtract(maxAge);
  await for (final entity in tempDir.list()) {
    final name = p.basename(entity.path);
    try {
      if (entity is Directory && _ephemeralTempDirs.contains(name)) {
        await _pruneStaleChildren(entity, maxAge: maxAge);
        continue;
      }
      if (entity is File &&
          _ephemeralTempPrefixes.any((prefix) => name.startsWith(prefix))) {
        if (entity.statSync().modified.isBefore(cutoff)) {
          await entity.delete();
        }
      }
    } catch (_) {}
  }
}
