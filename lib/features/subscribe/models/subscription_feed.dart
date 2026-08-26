// Mock subscription feed data.

import '../../subscribe/models/subscription_item.dart';

/// Mock subscribe feed — replace with real API later.
abstract final class MockSubscriptionFeed {
  static const _g = 'https://media.giphy.com/media';

  static const all = <SubscriptionItem>[
    SubscriptionItem(
      id: 'sub1',
      creatorName: 'Trend Clips',
      videoTitle: 'Daily trending moments',
      thumbnailUrl: '$_g/ICOgUNjpvO0PC/giphy.gif',
    ),
    SubscriptionItem(
      id: 'sub2',
      creatorName: 'Meme Factory',
      videoTitle: 'Best memes of the week',
      thumbnailUrl: '$_g/26ufdipQqU2lhNA4g/giphy.gif',
    ),
    SubscriptionItem(
      id: 'sub3',
      creatorName: 'Reaction Hub',
      videoTitle: 'Top reactions compilation',
      thumbnailUrl: '$_g/13CoXDiomFxmc0/giphy.gif',
    ),
    SubscriptionItem(
      id: 'sub4',
      creatorName: 'Transitions Pro',
      videoTitle: 'Smooth cut tutorials',
      thumbnailUrl: '$_g/xT9IgG50Fb7Mi0prBC/giphy.gif',
    ),
    SubscriptionItem(
      id: 'sub5',
      creatorName: 'Cinematic Bumps',
      videoTitle: 'Movie-style bumpers',
      thumbnailUrl: '$_g/l0HlNQ03J5JxX6lva/giphy.gif',
    ),
    SubscriptionItem(
      id: 'sub6',
      creatorName: 'Social Vibes',
      videoTitle: 'Share-worthy clips',
      thumbnailUrl: '$_g/3o7abKhOpu0NwenH3O/giphy.gif',
    ),
  ];
}
