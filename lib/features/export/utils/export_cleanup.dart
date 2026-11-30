import 'dart:io';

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
          if (run.statSync().modified.isBefore(cutoff)) {
            await run.delete(recursive: true);
          }
        } catch (_) {}
      }
    }
  } catch (_) {}
}
