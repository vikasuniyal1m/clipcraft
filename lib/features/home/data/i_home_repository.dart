// Abstract home repository contract (Dependency Inversion).
//
// Providers and notifiers depend on this interface, not [HomeRepository],
// so tests can inject a fake without changing call sites.

import '../../../core/api/api_result.dart';
import '../models/post_model.dart';

/// Contract for loading home/feed data.
abstract class IHomeRepository {
  /// Loads the list of posts.
  ///
  /// Returns [Success] with posts, or [Failure] — never throws.
  Future<Result<List<Post>>> fetchPosts();
}
