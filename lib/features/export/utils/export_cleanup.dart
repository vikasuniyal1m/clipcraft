import 'dart:io';

/// Newest modification time of [entity], or of any file nested under it.
///
/// A directory's own mtime only changes when direct children are added or
/// removed, so it can look "fresh" while every file inside is days old.
DateTime newestModifiedRecursive(FileSystemEntity entity) {
  if (entity is! Directory) return entity.statSync().modified;
  DateTime? newest;
  for (final child in entity.listSync(recursive: true)) {
    if (child is! File) continue;
    try {
      final modified = child.statSync().modified;
      if (newest == null || modified.isAfter(newest)) newest = modified;
    } catch (_) {}
  }
  // Empty folder: fall back to the folder's own timestamp.
  return newest ?? entity.statSync().modified;
}

/// Deletes old per-export work folders under `editor_exports/<projectId>/`.
///
/// Each export writes its output and intermediates into a fresh timestamped
/// folder that nothing else removes. Folders older than [maxAge] are no
/// longer reachable from the export screen, so they only waste storage.
/// Best-effort: errors are ignored.
Future<void> pruneOldExports(
  Directory exportsRoot, {
  Duration maxAge = const Duration(hours: 24),
}) async {
  try {
    if (!exportsRoot.existsSync()) return;
    final cutoff = DateTime.now().subtract(maxAge);
    await for (final project in exportsRoot.list()) {
      if (project is! Directory) continue;
      await for (final run in project.list()) {
        if (run is! Directory) continue;
        try {
          if (newestModifiedRecursive(run).isBefore(cutoff)) {
            await run.delete(recursive: true);
          }
        } catch (_) {}
      }
    }
  } catch (_) {}
}
