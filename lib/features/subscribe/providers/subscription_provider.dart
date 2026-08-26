// Riverpod state for the subscribe feed.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/subscription_item.dart';
import '../models/subscription_feed.dart';

/// Tracks the subscribe feed state and toggles subscriptions.
class SubscriptionNotifier extends StateNotifier<List<SubscriptionItem>> {
  /// Creates the notifier seeded with mock data.
  SubscriptionNotifier() : super(MockSubscriptionFeed.all);

  /// Toggles subscription for [itemId] and returns the updated item.
  SubscriptionItem toggleSubscription(String itemId) {
    final index = state.indexWhere((item) => item.id == itemId);
    if (index < 0) throw StateError('Unknown subscription item: $itemId');

    final item = state[index];
    final updated = item.copyWith(isSubscribed: !item.isSubscribed);
    state = List<SubscriptionItem>.from(state);
    state[index] = updated;
    return updated;
  }
}

/// Exposes the subscribe feed list.
final subscriptionFeedProvider =
    StateNotifierProvider<SubscriptionNotifier, List<SubscriptionItem>>(
  (ref) => SubscriptionNotifier(),
);
