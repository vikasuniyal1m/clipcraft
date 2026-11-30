// Resumable collage-editing drafts — saved as a JSON snapshot of the full
// [CollageProject] (layout, per-cell crop, filter, text/sticker/doodle
// overlay) plus a flattened PNG thumbnail for the drafts list, under the
// app's own documents directory (never touches the system gallery). Same
// pattern as photo_draft_repository.dart.

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/collage_project.dart';
import '../utils/collage_exporter.dart';

/// One entry in the drafts list — just enough to show a picker tile.
class CollageDraftSummary {
  const CollageDraftSummary({
    required this.id,
    required this.thumbnailPath,
    required this.savedAt,
  });

  final String id;
  final String thumbnailPath;
  final DateTime savedAt;
}

class CollageDraftRepository {
  Future<Directory> _draftsDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, 'collage_drafts'));
    if (!dir.existsSync()) await dir.create(recursive: true);
    return dir;
  }

  /// Saves (or overwrites, if [existingId] is given) a draft and returns its
  /// id. Renders a thumbnail PNG via the same export pipeline used for the
  /// final save, so the drafts list shows exactly what was left off.
  ///
  /// The thumbnail needs a full-resolution render, so pass
  /// [refreshThumbnail] false for frequent autosaves; it is still rendered
  /// when the draft has none yet.
  Future<String> saveDraft(
    CollageProject project, {
    String? existingId,
    bool refreshThumbnail = true,
  }) async {
    final dir = await _draftsDir();
    final id = existingId ?? DateTime.now().millisecondsSinceEpoch.toString();
    final draftDir = Directory(p.join(dir.path, id));
    if (!draftDir.existsSync()) await draftDir.create(recursive: true);

    final jsonFile = File(p.join(draftDir.path, 'project.json'));
    await jsonFile.writeAsString(jsonEncode(project.toJson()));

    final thumbDest = File(p.join(draftDir.path, 'thumb.png'));
    if (refreshThumbnail || !thumbDest.existsSync()) {
      final thumbPath = await exportCollageProject(project);
      try {
        await File(thumbPath).copy(thumbDest.path);
      } finally {
        // The render lands in the temp dir; don't leave a full-res PNG
        // behind for every save.
        try {
          await File(thumbPath).delete();
        } catch (_) {}
      }
    }

    return id;
  }

  Future<List<CollageDraftSummary>> listDrafts() async {
    final dir = await _draftsDir();
    if (!dir.existsSync()) return const [];
    final out = <CollageDraftSummary>[];
    for (final entry in dir.listSync()) {
      if (entry is! Directory) continue;
      final jsonFile = File(p.join(entry.path, 'project.json'));
      final thumbFile = File(p.join(entry.path, 'thumb.png'));
      if (!jsonFile.existsSync() || !thumbFile.existsSync()) continue;
      out.add(
        CollageDraftSummary(
          id: p.basename(entry.path),
          thumbnailPath: thumbFile.path,
          savedAt: jsonFile.statSync().modified,
        ),
      );
    }
    out.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return out;
  }

  Future<CollageProject?> loadDraft(String id) async {
    final dir = await _draftsDir();
    final jsonFile = File(p.join(dir.path, id, 'project.json'));
    if (!jsonFile.existsSync()) return null;
    try {
      final map =
          jsonDecode(await jsonFile.readAsString()) as Map<String, dynamic>;
      return CollageProject.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  Future<void> deleteDraft(String id) async {
    final dir = await _draftsDir();
    final draftDir = Directory(p.join(dir.path, id));
    if (draftDir.existsSync()) await draftDir.delete(recursive: true);
  }
}
