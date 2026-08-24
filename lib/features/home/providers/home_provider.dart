// Riverpod wiring for the home feature — copy this pattern for new features.
//
// Flow: repositoryProvider → postsProvider (AsyncNotifier) → screen watches
// AsyncValue and maps loading / error / data to core widgets.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_result.dart';
import '../../../core/providers/core_providers.dart';
import '../data/home_repository.dart';
import '../data/i_home_repository.dart';
import '../models/post_model.dart';

/// Exposes [IHomeRepository] built from the shared [apiServiceProvider].
final homeRepositoryProvider = Provider<IHomeRepository>((ref) {
  return HomeRepository(apiService: ref.watch(apiServiceProvider));
});

/// Loads and exposes posts as [AsyncValue<List<Post>>].
///
/// Converts repository [Result] into Riverpod states:
/// - [Success] → [AsyncData]
/// - [Failure] → [AsyncError] via [FailureException]
final postsProvider =
    AsyncNotifierProvider<PostsNotifier, List<Post>>(PostsNotifier.new);

/// Fetches posts on first read and supports refresh via invalidate/rebuild.
class PostsNotifier extends AsyncNotifier<List<Post>> {
  /// Loads posts when the provider is first watched (or after invalidate).
  ///
  /// Returns the post list on success; throws [FailureException] on failure
  /// so Riverpod surfaces [AsyncValue.hasError].
  @override
  Future<List<Post>> build() => _fetchPosts();

  /// Calls [HomeRepository.fetchPosts] and maps [Result] to data or throw.
  Future<List<Post>> _fetchPosts() async {
    final result = await ref.read(homeRepositoryProvider).fetchPosts();

    switch (result) {
      case Success(:final data):
        return data;
      case Failure(:final message, :final code):
        throw FailureException(message: message, code: code);
    }
  }

  /// Re-runs the fetch and updates [state] (optional explicit refresh helper).
  ///
  /// Screens can also call `ref.invalidate(postsProvider)` for the same effect.
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_fetchPosts);
  }
}
