// Local project persistence — one JSON file per project under app documents.
//
// Drift/SQLite can replace this adapter later without changing providers.

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/api/api_result.dart';
import '../models/canvas_preset.dart';
import '../models/editor_project.dart';
import '../utils/project_media_paths.dart';
import 'i_project_repository.dart';

/// File-based [IProjectRepository] implementation.
class ProjectRepository implements IProjectRepository {
  /// Creates a [ProjectRepository].
  ///
  /// [documentsDirectory] — Optional override for tests.
  ProjectRepository({Directory? documentsDirectory})
      : _documentsDirectoryOverride = documentsDirectory;

  final Directory? _documentsDirectoryOverride;

  static const String _projectsFolderName = 'editor_projects';

  static const List<String> _projectMediaFolders = [
    'editor_media',
    'editor_thumbs',
    'editor_covers',
    'editor_freeze',
    'editor_reverse',
  ];

  Directory? _projectsDir;

  /// In-memory project cache keyed by project id so rapid editor mutations and
  /// provider reloads read from RAM instead of re-parsing JSON from disk.
  final Map<String, EditorProject> _projectCache = {};

  /// Clears the in-memory project cache (useful for tests or hard reloads).
  void clearCache() => _projectCache.clear();

  /// Opens `{documents}/editor_projects/` (creates if missing).
  Future<Result<Directory>> _ensureProjectsDir() async {
    try {
      if (_projectsDir != null && _projectsDir!.existsSync()) {
        return Success(_projectsDir!);
      }

      final base = _documentsDirectoryOverride ??
          await getApplicationDocumentsDirectory();
      final dir = Directory(p.join(base.path, _projectsFolderName));
      if (!dir.existsSync()) {
        await dir.create(recursive: true);
      }
      _projectsDir = dir;
      return Success(dir);
    } catch (_) {
      return const Failure(
        message: 'Could not open project storage.',
        code: 'PROJECT_STORAGE_FAILED',
      );
    }
  }

  File _fileFor(Directory dir, String id) {
    return File(p.join(dir.path, '$id.json'));
  }

  Future<String> _documentsRoot() async {
    final base = _documentsDirectoryOverride ??
        await getApplicationDocumentsDirectory();
    return base.path;
  }

  EditorProject _parseProjectJson(Map<String, dynamic> json, String docsRoot) {
    final resolved = ProjectMediaPaths.absolutizeJson(json, docsRoot);
    return EditorProject.fromJson(resolved);
  }

  @override
  Future<Result<List<EditorProject>>> listProjects() async {
    final dirResult = await _ensureProjectsDir();
    final Directory dir;
    switch (dirResult) {
      case Failure(:final message, :final code):
        return Failure(message: message, code: code);
      case Success(:final data):
        dir = data;
    }

    try {
      final docsRoot = await _documentsRoot();
      final projects = <EditorProject>[];
      await for (final entity in dir.list()) {
        if (entity is! File || !entity.path.endsWith('.json')) continue;
        try {
          final contents = await entity.readAsString();
          // Decode off the UI isolate: project files grow with clips and layers.
          final json = await Isolate.run(
            () => jsonDecode(contents) as Map<String, dynamic>,
          );
          final parsed = _parseProjectJson(json, docsRoot);
          _projectCache[parsed.id] = parsed;
          projects.add(parsed);
        } catch (_) {
          // One corrupt project file must not take the whole list down.
          continue;
        }
      }
      projects.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return Success(projects);
    } catch (_) {
      return const Failure(
        message: 'Could not load projects.',
        code: 'PROJECT_LIST_FAILED',
      );
    }
  }

  @override
  Future<Result<EditorProject>> getProject(String id) async {
    final cached = _projectCache[id];
    if (cached != null) {
      return Success(cached);
    }

    final dirResult = await _ensureProjectsDir();
    switch (dirResult) {
      case Failure(:final message, :final code):
        return Failure(message: message, code: code);
      case Success(:final data):
        final file = _fileFor(data, id);
        if (!file.existsSync()) {
          return const Failure(
            message: 'Project not found.',
            code: 'NOT_FOUND',
          );
        }
        try {
          final json =
              jsonDecode(await file.readAsString()) as Map<String, dynamic>;
          final docsRoot = await _documentsRoot();
          final parsed = _parseProjectJson(json, docsRoot);
          _projectCache[id] = parsed;
          return Success(parsed);
        } catch (_) {
          return const Failure(
            message: 'Could not read project.',
            code: 'PROJECT_READ_FAILED',
          );
        }
    }
  }

  @override
  Future<Result<EditorProject>> createProject({
    required String name,
    required CanvasPreset canvasPreset,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return const Failure(
        message: 'Project name is required.',
        code: 'VALIDATION',
      );
    }

    final dirResult = await _ensureProjectsDir();
    switch (dirResult) {
      case Failure(:final message, :final code):
        return Failure(message: message, code: code);
      case Success(:final data):
        final project = EditorProject.create(
          id: _newProjectId(),
          name: trimmed,
          canvasPreset: canvasPreset,
        );
        try {
          final file = _fileFor(data, project.id);
          await file.writeAsString(jsonEncode(project.toJson()));
          _projectCache[project.id] = project;
          return Success(project);
        } catch (_) {
          return const Failure(
            message: 'Could not save project.',
            code: 'PROJECT_CREATE_FAILED',
          );
        }
    }
  }

  @override
  Future<Result<EditorProject>> renameProject({
    required String id,
    required String name,
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return const Failure(
        message: 'Project name is required.',
        code: 'VALIDATION',
      );
    }

    final existing = await getProject(id);
    switch (existing) {
      case Failure(:final message, :final code):
        return Failure(message: message, code: code);
      case Success(:final data):
        final updated = data.copyWith(
          name: trimmed,
          updatedAt: DateTime.now().toUtc(),
        );
        return _save(updated);
    }
  }

  @override
  Future<Result<void>> deleteProject(String id) async {
    final dirResult = await _ensureProjectsDir();
    switch (dirResult) {
      case Failure(:final message, :final code):
        return Failure(message: message, code: code);
      case Success(:final data):
        final file = _fileFor(data, id);
        if (!file.existsSync()) {
          return const Failure(
            message: 'Project not found.',
            code: 'NOT_FOUND',
          );
        }
        try {
          await file.delete();
          _projectCache.remove(id);
          await _deleteProjectMedia(id);
          return const Success<void>(null);
        } catch (_) {
          return const Failure(
            message: 'Could not delete project.',
            code: 'PROJECT_DELETE_FAILED',
          );
        }
    }
  }

  @override
  Future<Result<EditorProject>> copyProject(String id) async {
    final existing = await getProject(id);
    switch (existing) {
      case Failure(:final message, :final code):
        return Failure(message: message, code: code);
      case Success(:final data):
        final now = DateTime.now().toUtc();
        final copyId = _newProjectId();
        final copyName = data.name.endsWith(' Copy')
            ? '${data.name} 2'
            : '${data.name} Copy';

        // Isolate media files so deleting the original project never destroys
        // clips, audio, or thumbnails referenced by the copy.
        await _copyProjectMedia(fromProjectId: id, toProjectId: copyId);

        final rewrittenJson = ProjectMediaPaths.rewriteProjectIdInJson(
          data.toJson(),
          fromProjectId: id,
          toProjectId: copyId,
          folders: _projectMediaFolders,
        );
        final rewritten = EditorProject.fromJson(rewrittenJson);

        final copy = EditorProject(
          id: copyId,
          name: copyName,
          canvas: rewritten.canvas,
          createdAt: now,
          updatedAt: now,
          version: rewritten.version,
          videoClips: rewritten.videoClips,
          audioTracks: rewritten.audioTracks,
          textLayers: rewritten.textLayers,
          stickerLayers: rewritten.stickerLayers,
          pipLayers: rewritten.pipLayers,
          overlayStack: rewritten.overlayStack,
          originalAudioVolume: rewritten.originalAudioVolume,
          originalAudioMuted: rewritten.originalAudioMuted,
          originalAudioDenoise: rewritten.originalAudioDenoise,
          originalAudioVoiceEnhance: rewritten.originalAudioVoiceEnhance,
          originalAudioVoiceEffect: rewritten.originalAudioVoiceEffect,
          originalAudioPitchSemitones: rewritten.originalAudioPitchSemitones,
          autoDuckMusic: rewritten.autoDuckMusic,
          look: rewritten.look,
        );
        return _save(copy);
    }
  }

  Future<void> _copyProjectMedia({
    required String fromProjectId,
    required String toProjectId,
  }) async {
    try {
      final docsBase = _documentsDirectoryOverride ??
          await getApplicationDocumentsDirectory();
      await _copyFoldersUnderRoot(
        rootPath: docsBase.path,
        fromProjectId: fromProjectId,
        toProjectId: toProjectId,
      );
      if (_documentsDirectoryOverride == null) {
        final cacheBase = await getApplicationCacheDirectory();
        await _copyFoldersUnderRoot(
          rootPath: cacheBase.path,
          fromProjectId: fromProjectId,
          toProjectId: toProjectId,
        );
      }
    } catch (_) {
      // Best-effort: preserve any files that did copy.
    }
  }

  Future<void> _copyFoldersUnderRoot({
    required String rootPath,
    required String fromProjectId,
    required String toProjectId,
  }) async {
    for (final folder in _projectMediaFolders) {
      final srcDir = Directory(p.join(rootPath, folder, fromProjectId));
      if (!srcDir.existsSync()) continue;
      final dstDir = Directory(p.join(rootPath, folder, toProjectId));
      await _copyDirectoryRecursive(srcDir, dstDir);
    }
  }

  Future<void> _copyDirectoryRecursive(Directory src, Directory dst) async {
    if (!dst.existsSync()) {
      await dst.create(recursive: true);
    }
    await for (final entity in src.list(followLinks: false)) {
      final targetPath = p.join(dst.path, p.basename(entity.path));
      if (entity is Directory) {
        await _copyDirectoryRecursive(entity, Directory(targetPath));
      } else if (entity is File) {
        await entity.copy(targetPath);
      }
    }
  }

  @override
  Future<Result<EditorProject>> saveProject(EditorProject project) async {
    final updated = project.copyWith(updatedAt: DateTime.now().toUtc());
    return _save(updated);
  }

  Future<void> _deleteProjectMedia(String projectId) async {
    try {
      final base = _documentsDirectoryOverride ??
          await getApplicationDocumentsDirectory();
      for (final folder in _projectMediaFolders) {
        final dir = Directory(p.join(base.path, folder, projectId));
        if (dir.existsSync()) {
          await dir.delete(recursive: true);
        }
      }
      if (_documentsDirectoryOverride == null) {
        final cacheBase = await getApplicationCacheDirectory();
        for (final folder in [..._projectMediaFolders, 'editor_stt']) {
          final dir = Directory(p.join(cacheBase.path, folder, projectId));
          if (dir.existsSync()) {
            await dir.delete(recursive: true);
          }
        }
      }
    } catch (_) {
      // Best-effort cleanup; project JSON is already removed.
    }
  }

  /// Writes [project] JSON to disk.
  Future<Result<EditorProject>> _save(EditorProject project) async {
    final dirResult = await _ensureProjectsDir();
    switch (dirResult) {
      case Failure(:final message, :final code):
        return Failure(message: message, code: code);
      case Success(:final data):
        try {
          final file = _fileFor(data, project.id);
          final docsRoot = await _documentsRoot();
          final stored = ProjectMediaPaths.relativizeJson(
            project.toJson(),
            docsRoot,
          );
          // Write-then-rename so a crash mid-write can't leave a truncated
          // (unreadable) project file behind.
          final tmp = File('${file.path}.tmp');
          await tmp.writeAsString(jsonEncode(stored), flush: true);
          await tmp.rename(file.path);
          _projectCache[project.id] = project;
          return Success(project);
        } catch (_) {
          return const Failure(
            message: 'Could not save project.',
            code: 'PROJECT_SAVE_FAILED',
          );
        }
    }
  }

  /// Generates a UUID-style id without an extra package.
  static String _newProjectId() {
    final random = Random.secure();
    String hex(int byteCount) {
      return List.generate(
        byteCount,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
    }

    return '${hex(4)}-${hex(2)}-${hex(2)}-${hex(2)}-${hex(6)}';
  }
}
