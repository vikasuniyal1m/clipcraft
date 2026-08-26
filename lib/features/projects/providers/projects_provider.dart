// Riverpod wiring for the projects feature (local editor drafts).

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_result.dart';
import '../data/i_project_repository.dart';
import '../data/i_sticker_repository.dart';
import '../data/project_repository.dart';
import '../data/sticker_repository.dart';
import '../models/editor_project.dart';
import '../models/sticker.dart';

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

/// Exposes [IStickerRepository] for sticker catalog operations.
final stickerRepositoryProvider = Provider<IStickerRepository>((ref) {
  return StickerRepository();
});

/// Loads all stickers in the catalog.
final stickersProvider =
    AsyncNotifierProvider<StickersNotifier, List<Sticker>>(
  StickersNotifier.new,
);

/// Fetches stickers from [IStickerRepository].
class StickersNotifier extends AsyncNotifier<List<Sticker>> {
  @override
  Future<List<Sticker>> build() => _load();

  Future<List<Sticker>> _load() async {
    final result = await ref.read(stickerRepositoryProvider).getStickers();
    switch (result) {
      case Success(:final data):
        return data;
      case Failure(:final message, :final code):
        throw FailureException(message: message, code: code);
    }
  }

  /// Loads stickers filtered by category.
  Future<void> loadByCategory(StickerCategory category) async {
    // Avoid "Tried to modify a provider while the widget tree was building"
    // when callers invoke this from initState / tab listeners.
    await Future<void>.delayed(Duration.zero);
    state = const AsyncLoading();
    final result = await ref.read(stickerRepositoryProvider).getStickersByCategory(category);
    switch (result) {
      case Success(:final data):
        state = AsyncData(data);
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
    }
  }

  /// Searches stickers by query.
  Future<void> search(String query) async {
    await Future<void>.delayed(Duration.zero);
    state = const AsyncLoading();
    final result = await ref.read(stickerRepositoryProvider).searchStickers(query);
    switch (result) {
      case Success(:final data):
        state = AsyncData(data);
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
    }
  }

  /// Refreshes the sticker list.
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_load);
  }
}

/// Loads recently used stickers.
final recentlyUsedStickersProvider =
    AsyncNotifierProvider<RecentlyUsedStickersNotifier, List<Sticker>>(
  RecentlyUsedStickersNotifier.new,
);

/// Fetches recently used stickers from [IStickerRepository].
class RecentlyUsedStickersNotifier extends AsyncNotifier<List<Sticker>> {
  @override
  Future<List<Sticker>> build() => _load();

  Future<List<Sticker>> _load() async {
    final result = await ref.read(stickerRepositoryProvider).getRecentlyUsed();
    switch (result) {
      case Success(:final data):
        return data;
      case Failure(:final message, :final code):
        throw FailureException(message: message, code: code);
    }
  }

  /// Adds a sticker to recently used.
  Future<void> addToRecentlyUsed(String stickerId) async {
    await ref.read(stickerRepositoryProvider).addToRecentlyUsed(stickerId);
    state = await AsyncValue.guard(_load);
  }

  /// Refreshes recently used stickers.
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_load);
  }
}
