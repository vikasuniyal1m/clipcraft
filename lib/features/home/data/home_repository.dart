// Home feature data layer — talks to the network via [ApiService] only.
//
// Keep endpoints and JSON parsing here; UI and providers stay free of Dio.

import '../../../core/api/api_result.dart';
import '../../../core/api/api_service.dart';
import '../models/post_model.dart';
import 'i_home_repository.dart';

/// Fetches home-related remote data using the shared [ApiService].
///
/// This is the reference repository pattern: inject [ApiService], return
/// [Result], never throw to callers.
class HomeRepository implements IHomeRepository {
  /// Creates a [HomeRepository].
  ///
  /// [apiService] — Shared networking facade from core providers.
  HomeRepository({required this.apiService});

  /// Shared networking facade used by this repository.
  final ApiService apiService;

  /// Placeholder posts endpoint for the starter-kit pattern demo.
  static const String postsUrl =
      'https://jsonplaceholder.typicode.com/posts';

  /// Loads the list of posts from the placeholder API.
  ///
  /// Returns [Success] with parsed [Post]s, or [Failure] with a user-facing
  /// message — never throws.
  @override
  Future<Result<List<Post>>> fetchPosts() {
    return apiService.get<List<Post>>(
      postsUrl,
      parser: (data) {
        final list = data as List<dynamic>;
        return list
            .map((item) => Post.fromJson(item as Map<String, dynamic>))
            .toList();
      },
    );
  }
}
