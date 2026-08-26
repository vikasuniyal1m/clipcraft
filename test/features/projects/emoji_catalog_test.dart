import 'package:flutter_starter_kit/features/projects/data/emoji_catalog.dart';
import 'package:flutter_starter_kit/features/projects/models/sticker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('emoji catalog items are unique Stickers of type emoji', () {
    final ids = kEmojiStickers.map((s) => s.id).toSet();
    expect(ids.length, kEmojiStickers.length);
    expect(kEmojiStickers.every((s) => s.isEmoji), isTrue);
    expect(
      kEmojiStickers.every((s) => s.category == StickerCategory.emoji),
      isTrue,
    );
    expect(kEmojiStickers.first.source, isNotEmpty);
  });

  test('idForGlyph is stable for the same glyph', () {
    expect(Sticker.idForGlyph('😀'), Sticker.idForGlyph('😀'));
    expect(Sticker.idForGlyph('😀'), isNot(Sticker.idForGlyph('😂')));
  });
}
