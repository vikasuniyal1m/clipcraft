// Subscription feed item — creator + sample video.

/// A creator/video row in the subscribe feed.
class SubscriptionItem {
  /// Creates a [SubscriptionItem].
  const SubscriptionItem({
    required this.id,
    required this.creatorName,
    required this.videoTitle,
    required this.thumbnailUrl,
    this.isSubscribed = false,
  });

  /// Unique feed item id.
  final String id;

  /// Creator display name.
  final String creatorName;

  /// Video title / caption.
  final String videoTitle;

  /// Thumbnail image URL.
  final String thumbnailUrl;

  /// Whether the user has subscribed to this creator.
  final bool isSubscribed;

  /// Returns a copy with [isSubscribed] toggled.
  SubscriptionItem copyWith({bool? isSubscribed}) {
    return SubscriptionItem(
      id: id,
      creatorName: creatorName,
      videoTitle: videoTitle,
      thumbnailUrl: thumbnailUrl,
      isSubscribed: isSubscribed ?? this.isSubscribed,
    );
  }
}
