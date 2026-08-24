// Riverpod wiring for the projects feature (local editor drafts).

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_result.dart';
import '../data/i_project_repository.dart';
import '../data/project_repository.dart';
import '../models/editor_project.dart';

/// Exposes [IProjectRepository] for local project JSON storage.
final projectRepositoryProvider = Provider<IProjectRepository>((ref) {
  return ProjectRepository();
});

/// Loads all saved projects as [AsyncValue<List<EditorProject>>].
final projectsListProvider =
    AsyncNotifierProvider<ProjectsListNotifier, List<EditorProject>>(
  ProjectsListNotifier.new,
);

/// Fetches the project list from [IProjectRepository].
class ProjectsListNotifier extends AsyncNotifier<List<EditorProject>> {
  @override
  Future<List<EditorProject>> build() => _load();

  Future<List<EditorProject>> _load() async {
    final result = await ref.read(projectRepositoryProvider).listProjects();
    switch (result) {
      case Success(:final data):
        return data;
      case Failure(:final message, :final code):
        throw FailureException(message: message, code: code);
    }
  }

  /// Re-fetches projects (same as [ref.invalidate(projectsListProvider)]).
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_load);
  }
}
