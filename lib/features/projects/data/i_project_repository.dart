// Abstract project repository contract (Dependency Inversion).

import '../../../core/api/api_result.dart';
import '../models/canvas_preset.dart';
import '../models/editor_project.dart';

/// Contract for local editor project persistence.
abstract class IProjectRepository {
  /// Loads all projects sorted by [EditorProject.updatedAt] descending.
  Future<Result<List<EditorProject>>> listProjects();

  /// Loads a single project by [id].
  Future<Result<EditorProject>> getProject(String id);

  /// Creates and persists a new project.
  Future<Result<EditorProject>> createProject({
    required String name,
    required CanvasPreset canvasPreset,
  });

  /// Renames an existing project.
  Future<Result<EditorProject>> renameProject({
    required String id,
    required String name,
  });

  /// Deletes a project and its on-disk JSON file.
  Future<Result<void>> deleteProject(String id);

  /// Duplicates a project as a new draft.
  Future<Result<EditorProject>> copyProject(String id);

  /// Persists an updated [project] document (clips, metadata, etc.).
  Future<Result<EditorProject>> saveProject(EditorProject project);
}
