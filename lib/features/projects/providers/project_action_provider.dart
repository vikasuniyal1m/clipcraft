// Create / rename / delete actions for editor projects.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_result.dart';
import '../models/canvas_preset.dart';
import '../models/editor_project.dart';
import 'projects_provider.dart';

/// Form mutations for project CRUD (loading / error separate from list stream).
final projectActionProvider =
    AsyncNotifierProvider<ProjectActionNotifier, void>(
  ProjectActionNotifier.new,
);

/// Handles project create, rename, and delete operations.
class ProjectActionNotifier extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  /// Creates a project and refreshes [projectsListProvider] on success.
  ///
  /// Returns the new [EditorProject] or `null` on failure / validation.
  Future<EditorProject?> createProject({
    required String name,
    required CanvasPreset canvasPreset,
  }) async {
    state = const AsyncLoading();
    final result = await ref.read(projectRepositoryProvider).createProject(
          name: name,
          canvasPreset: canvasPreset,
        );

    switch (result) {
      case Success(:final data):
        state = const AsyncData(null);
        ref.invalidate(projectsListProvider);
        return data;
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return null;
    }
  }

  /// Renames a project and refreshes the list on success.
  Future<bool> renameProject({
    required String id,
    required String name,
  }) async {
    state = const AsyncLoading();
    final result = await ref.read(projectRepositoryProvider).renameProject(
          id: id,
          name: name,
        );

    switch (result) {
      case Success():
        state = const AsyncData(null);
        ref.invalidate(projectsListProvider);
        return true;
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
    }
  }

  /// Deletes a project and refreshes the list on success.
  Future<bool> deleteProject(String id) async {
    state = const AsyncLoading();
    final result =
        await ref.read(projectRepositoryProvider).deleteProject(id);

    switch (result) {
      case Success():
        state = const AsyncData(null);
        ref.invalidate(projectsListProvider);
        return true;
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
    }
  }

  /// Duplicates a project draft and refreshes the list on success.
  Future<EditorProject?> copyProject(String id) async {
    state = const AsyncLoading();
    final result = await ref.read(projectRepositoryProvider).copyProject(id);

    switch (result) {
      case Success(:final data):
        state = const AsyncData(null);
        ref.invalidate(projectsListProvider);
        return data;
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return null;
    }
  }
}
