// GIF sticker catalog exposed as [Sticker] records.

import '../models/sticker.dart';

/// GIF browser groups (subset of [StickerCategory.gif]).
enum GifGroup {
  reactions,
  funny,
  love,
  party,
  animals,
}

/// Display label for a [GifGroup].
String gifGroupLabel(GifGroup group) {
  switch (group) {
    case GifGroup.reactions:
      return 'Reactions';
    case GifGroup.funny:
      return 'Funny';
    case GifGroup.love:
      return 'Love';
    case GifGroup.party:
      return 'Party';
    case GifGroup.animals:
      return 'Animals';
  }
}

Sticker _gif(String id, String name, String giphyId, GifGroup group) {
  final url = 'https://media.giphy.com/media/$giphyId/giphy.gif';
  return Sticker(
    id: 'gif_$id',
    name: name,
    source: url,
    thumbnail: url,
    category: StickerCategory.gif,
    type: StickerType.gif,
    isAnimated: true,
    metadata: {'group': group.name, 'giphyId': giphyId},
  );
}

GifGroup gifGroupOf(Sticker sticker) {
  final raw = sticker.metadata?['group'] as String?;
  for (final group in GifGroup.values) {
    if (group.name == raw) return group;
  }
  return GifGroup.reactions;
}

/// GIF stickers used by the catalog and GIF browser.
final List<Sticker> kGifStickers = [
  _gif('cat', 'Cat', 'mlvseq9yvZhba', GifGroup.animals),
  _gif('cat2', 'Cat stare', 'VbnUQpnihPSIgILuDv', GifGroup.animals),
  _gif('puppy', 'Puppy', 'd3mlE7uhX8KbJLIA', GifGroup.animals),
  _gif('dog', 'Dog', '3oriO0OEd9QIDdllqo', GifGroup.animals),
  _gif('lol', 'LOL', '5GoVLqeAOo6PK', GifGroup.funny),
  _gif('laugh', 'Laugh', '13CoXDiomFxmc0', GifGroup.funny),
  _gif('rofl', 'ROFL', '26BRuo6eRewS4nsIC', GifGroup.funny),
  _gif('mind', 'Mind blown', 'l3q2K5jinAlChoCLS', GifGroup.funny),
  _gif('heart', 'Heart', '3oEjI6SIIHBdRxXI40', GifGroup.love),
  _gif('kiss', 'Kiss', 'xT9IgG50Fb7Mi0prBC', GifGroup.love),
  _gif('love', 'Love', 'l0MYt5jPR6QX5pnqM', GifGroup.love),
  _gif('party', 'Party', 'ICOgUNjpvO0PC', GifGroup.party),
  _gif('confetti', 'Confetti', '3o7abKhOpu0NwenH3O', GifGroup.party),
  _gif('celebrate', 'Celebrate', '26ufdipQqU2lhNA4g', GifGroup.party),
  _gif('wow', 'Wow', '3o6Zt4HU9qB8lNiFSs', GifGroup.reactions),
  _gif('yes', 'Yes', '26BRv0ThAp56FxASs', GifGroup.reactions),
  _gif('no', 'No', 'l0MYC0LajbaPoEADu', GifGroup.reactions),
  _gif('clap', 'Clap', 'wIvQlOWihZNV6', GifGroup.reactions),
  _gif('thumbs', 'Thumbs up', 'JIX9tEAiOfLEAOEAss', GifGroup.reactions),
  _gif('fire', 'Fire', '13Co7DWhnie0yeQ', GifGroup.reactions),
];
