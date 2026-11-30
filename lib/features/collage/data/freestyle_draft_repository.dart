// Resumable freestyle-collage drafts — same pattern as
// collage_draft_repository.dart: a JSON snapshot of the full
// [FreestyleProject] plus a flattened PNG thumbnail, under the app's own
// documents directory (never touches the system gallery).

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/freestyle_project.dart';
import '../utils/freestyle_exporter.dart';

/// One entry in the drafts list — just enough to show a picker tile.
class FreestyleDraftSummary {
  const FreestyleDraftSummary({
    required this.id,
    required this.thumbnailPath,
    required this.savedAt,
  });

  final String id;
  final String thumbnailPath;
  final DateTime savedAt;
}

class FreestyleDraftRepository {
  /// [folderName] lets a second entry point (AI Blend — the exact same
  /// freestyle canvas under the hood, see collage_editor_screen.dart) keep
  /// its own separate drafts list instead of mixing into Freestyle's.
  FreestyleDraftRepository({this.folderName = 'freestyle_drafts'});

  final String folderName;

  Future<Directory> _draftsDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(docs.path, folderName));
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
    FreestyleProject project, {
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
      final thumbPath = await exportFreestyleProject(project);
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

  Future<List<FreestyleDraftSummary>> listDrafts() async {
    final dir = await _draftsDir();
    if (!dir.existsSync()) return const [];
    final out = <FreestyleDraftSummary>[];
    for (final entry in dir.listSync()) {
      if (entry is! Directory) continue;
      final jsonFile = File(p.join(entry.path, 'project.json'));
      final thumbFile = File(p.join(entry.path, 'thumb.png'));
      if (!jsonFile.existsSync() || !thumbFile.existsSync()) continue;
      out.add(
        FreestyleDraftSummary(
          id: p.basename(entry.path),
          thumbnailPath: thumbFile.path,
          savedAt: jsonFile.statSync().modified,
        ),
      );
    }
    out.sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return out;
  }

  Future<FreestyleProject?> loadDraft(String id) async {
    final dir = await _draftsDir();
    final jsonFile = File(p.join(dir.path, id, 'project.json'));
    if (!jsonFile.existsSync()) return null;
    try {
      final map =
          jsonDecode(await jsonFile.readAsString()) as Map<String, dynamic>;
      return FreestyleProject.fromJson(map);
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
