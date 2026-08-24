// Sample Post model for the home feature Riverpod pattern demo.
//
// Replace with your domain model when copying this feature folder.

/// A blog post returned by the placeholder JSONPlaceholder API.
///
/// Fields mirror `https://jsonplaceholder.typicode.com/posts`.
class Post {
  /// Creates a [Post].
  ///
  /// [id] — Unique post identifier.
  /// [title] — Post title.
  /// [body] — Post body text.
  const Post({
    required this.id,
    required this.title,
    required this.body,
  });

  /// Unique post id.
  final int id;

  /// Post title.
  final String title;

  /// Post body content.
  final String body;

  /// Builds a [Post] from a JSON map.
  ///
  /// [json] — Decoded JSON object with `id`, `title`, and `body` keys.
  factory Post.fromJson(Map<String, dynamic> json) {
    return Post(
      id: json['id'] as int,
      title: json['title'] as String,
      body: json['body'] as String,
    );
  }

  /// Serializes this post to a JSON map.
  ///
  /// Returns a `Map` suitable for encoding or local persistence.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'body': body,
    };
  }
}
