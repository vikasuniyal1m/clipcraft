import 'package:flutter_starter_kit/features/projects/data/gif_catalog.dart';
import 'package:flutter_starter_kit/features/projects/models/sticker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('gif catalog items are unique Stickers of type gif', () {
    final ids = kGifStickers.map((s) => s.id).toSet();
    expect(ids.length, kGifStickers.length);
    expect(kGifStickers.every((s) => s.isGif), isTrue);
    expect(
      kGifStickers.every((s) => s.category == StickerCategory.gif),
      isTrue,
    );
    expect(kGifStickers.every((s) => s.isAnimated), isTrue);
    expect(kGifStickers.first.source, contains('.gif'));
  });

  test('gifGroupOf reads metadata group', () {
    expect(gifGroupOf(kGifStickers.firstWhere((s) => s.id == 'gif_cat')),
        GifGroup.animals);
    expect(gifGroupOf(kGifStickers.firstWhere((s) => s.id == 'gif_lol')),
        GifGroup.funny);
  });
}
