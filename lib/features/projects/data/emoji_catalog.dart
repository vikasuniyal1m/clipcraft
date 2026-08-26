// Unicode emoji catalog exposed as [Sticker] records.

import '../models/sticker.dart';

/// Emoji browser groups (subset of [StickerCategory.emoji]).
enum EmojiGroup {
  smileys,
  people,
  animals,
  food,
  travel,
  objects,
  symbols,
}

/// Display label for an [EmojiGroup].
String emojiGroupLabel(EmojiGroup group) {
  switch (group) {
    case EmojiGroup.smileys:
      return 'Smileys';
    case EmojiGroup.people:
      return 'People';
    case EmojiGroup.animals:
      return 'Animals';
    case EmojiGroup.food:
      return 'Food';
    case EmojiGroup.travel:
      return 'Travel';
    case EmojiGroup.objects:
      return 'Objects';
    case EmojiGroup.symbols:
      return 'Symbols';
  }
}

Sticker _emoji(String glyph, String name, EmojiGroup group) {
  return Sticker(
    id: Sticker.idForGlyph(glyph),
    name: name,
    source: glyph,
    thumbnail: glyph,
    category: StickerCategory.emoji,
    type: StickerType.emoji,
    metadata: {'group': group.name},
  );
}

EmojiGroup? emojiGroupOf(Sticker sticker) {
  final raw = sticker.metadata?['group'] as String?;
  if (raw == null) return EmojiGroup.smileys;
  for (final group in EmojiGroup.values) {
    if (group.name == raw) return group;
  }
  return EmojiGroup.smileys;
}

/// Emoji stickers used by the catalog and emoji browser.
final List<Sticker> kEmojiStickers = [
  _emoji('😀', 'Grinning', EmojiGroup.smileys),
  _emoji('😃', 'Grinning big eyes', EmojiGroup.smileys),
  _emoji('😄', 'Grinning squint', EmojiGroup.smileys),
  _emoji('😁', 'Beaming', EmojiGroup.smileys),
  _emoji('😆', 'Grinning squint laugh', EmojiGroup.smileys),
  _emoji('😅', 'Grinning sweat', EmojiGroup.smileys),
  _emoji('🤣', 'ROFL', EmojiGroup.smileys),
  _emoji('😂', 'Tears of joy', EmojiGroup.smileys),
  _emoji('🙂', 'Slightly smiling', EmojiGroup.smileys),
  _emoji('😉', 'Winking', EmojiGroup.smileys),
  _emoji('😊', 'Smiling eyes', EmojiGroup.smileys),
  _emoji('😇', 'Halo', EmojiGroup.smileys),
  _emoji('🥰', 'Smiling hearts', EmojiGroup.smileys),
  _emoji('😍', 'Heart eyes', EmojiGroup.smileys),
  _emoji('🤩', 'Star struck', EmojiGroup.smileys),
  _emoji('😘', 'Blowing kiss', EmojiGroup.smileys),
  _emoji('😗', 'Kissing', EmojiGroup.smileys),
  _emoji('😋', 'Savoring', EmojiGroup.smileys),
  _emoji('😜', 'Winking tongue', EmojiGroup.smileys),
  _emoji('🤪', 'Zany', EmojiGroup.smileys),
  _emoji('😝', 'Squinting tongue', EmojiGroup.smileys),
  _emoji('🤑', 'Money mouth', EmojiGroup.smileys),
  _emoji('🤗', 'Hugging', EmojiGroup.smileys),
  _emoji('🤭', 'Hand over mouth', EmojiGroup.smileys),
  _emoji('🤫', 'Shushing', EmojiGroup.smileys),
  _emoji('🤔', 'Thinking', EmojiGroup.smileys),
  _emoji('😐', 'Neutral', EmojiGroup.smileys),
  _emoji('😏', 'Smirking', EmojiGroup.smileys),
  _emoji('😒', 'Unamused', EmojiGroup.smileys),
  _emoji('🙄', 'Eye roll', EmojiGroup.smileys),
  _emoji('😬', 'Grimacing', EmojiGroup.smileys),
  _emoji('😔', 'Pensive', EmojiGroup.smileys),
  _emoji('😪', 'Sleepy', EmojiGroup.smileys),
  _emoji('😴', 'Sleeping', EmojiGroup.smileys),
  _emoji('😷', 'Mask', EmojiGroup.smileys),
  _emoji('🤒', 'Thermometer', EmojiGroup.smileys),
  _emoji('🥵', 'Hot', EmojiGroup.smileys),
  _emoji('🥶', 'Cold', EmojiGroup.smileys),
  _emoji('😎', 'Sunglasses', EmojiGroup.smileys),
  _emoji('🤓', 'Nerd', EmojiGroup.smileys),
  _emoji('😕', 'Confused', EmojiGroup.smileys),
  _emoji('😟', 'Worried', EmojiGroup.smileys),
  _emoji('🙁', 'Slightly frowning', EmojiGroup.smileys),
  _emoji('😮', 'Open mouth', EmojiGroup.smileys),
  _emoji('😲', 'Astonished', EmojiGroup.smileys),
  _emoji('😳', 'Flushed', EmojiGroup.smileys),
  _emoji('🥺', 'Pleading', EmojiGroup.smileys),
  _emoji('😢', 'Crying', EmojiGroup.smileys),
  _emoji('😭', 'Loudly crying', EmojiGroup.smileys),
  _emoji('😤', 'Steam', EmojiGroup.smileys),
  _emoji('😠', 'Angry', EmojiGroup.smileys),
  _emoji('😡', 'Pouting', EmojiGroup.smileys),
  _emoji('🤯', 'Exploding head', EmojiGroup.smileys),
  _emoji('😱', 'Scream', EmojiGroup.smileys),
  _emoji('👋', 'Waving', EmojiGroup.people),
  _emoji('🤚', 'Raised hand', EmojiGroup.people),
  _emoji('✋', 'Hand', EmojiGroup.people),
  _emoji('🖖', 'Vulcan', EmojiGroup.people),
  _emoji('👌', 'OK', EmojiGroup.people),
  _emoji('✌️', 'Victory', EmojiGroup.people),
  _emoji('🤞', 'Crossed fingers', EmojiGroup.people),
  _emoji('🤟', 'Love you', EmojiGroup.people),
  _emoji('🤘', 'Horns', EmojiGroup.people),
  _emoji('👍', 'Thumbs up', EmojiGroup.people),
  _emoji('👎', 'Thumbs down', EmojiGroup.people),
  _emoji('👏', 'Clapping', EmojiGroup.people),
  _emoji('🙌', 'Raising hands', EmojiGroup.people),
  _emoji('🫶', 'Heart hands', EmojiGroup.people),
  _emoji('💪', 'Bicep', EmojiGroup.people),
  _emoji('🙏', 'Folded hands', EmojiGroup.people),
  _emoji('👀', 'Eyes', EmojiGroup.people),
  _emoji('🐶', 'Dog', EmojiGroup.animals),
  _emoji('🐱', 'Cat', EmojiGroup.animals),
  _emoji('🐭', 'Mouse', EmojiGroup.animals),
  _emoji('🐹', 'Hamster', EmojiGroup.animals),
  _emoji('🐰', 'Rabbit', EmojiGroup.animals),
  _emoji('🦊', 'Fox', EmojiGroup.animals),
  _emoji('🐻', 'Bear', EmojiGroup.animals),
  _emoji('🐼', 'Panda', EmojiGroup.animals),
  _emoji('🐨', 'Koala', EmojiGroup.animals),
  _emoji('🐯', 'Tiger', EmojiGroup.animals),
  _emoji('🦁', 'Lion', EmojiGroup.animals),
  _emoji('🐮', 'Cow', EmojiGroup.animals),
  _emoji('🐷', 'Pig', EmojiGroup.animals),
  _emoji('🐸', 'Frog', EmojiGroup.animals),
  _emoji('🐵', 'Monkey', EmojiGroup.animals),
  _emoji('🦄', 'Unicorn', EmojiGroup.animals),
  _emoji('🐝', 'Bee', EmojiGroup.animals),
  _emoji('🦋', 'Butterfly', EmojiGroup.animals),
  _emoji('🍎', 'Apple', EmojiGroup.food),
  _emoji('🍊', 'Orange', EmojiGroup.food),
  _emoji('🍋', 'Lemon', EmojiGroup.food),
  _emoji('🍌', 'Banana', EmojiGroup.food),
  _emoji('🍉', 'Watermelon', EmojiGroup.food),
  _emoji('🍇', 'Grapes', EmojiGroup.food),
  _emoji('🍓', 'Strawberry', EmojiGroup.food),
  _emoji('🍑', 'Peach', EmojiGroup.food),
  _emoji('🍕', 'Pizza', EmojiGroup.food),
  _emoji('🍔', 'Burger', EmojiGroup.food),
  _emoji('🍟', 'Fries', EmojiGroup.food),
  _emoji('🌮', 'Taco', EmojiGroup.food),
  _emoji('🍣', 'Sushi', EmojiGroup.food),
  _emoji('🍩', 'Donut', EmojiGroup.food),
  _emoji('🍪', 'Cookie', EmojiGroup.food),
  _emoji('🎂', 'Cake', EmojiGroup.food),
  _emoji('☕', 'Coffee', EmojiGroup.food),
  _emoji('🧋', 'Boba', EmojiGroup.food),
  _emoji('🚗', 'Car', EmojiGroup.travel),
  _emoji('🚕', 'Taxi', EmojiGroup.travel),
  _emoji('🚌', 'Bus', EmojiGroup.travel),
  _emoji('🚎', 'Trolley', EmojiGroup.travel),
  _emoji('🚓', 'Police car', EmojiGroup.travel),
  _emoji('🚑', 'Ambulance', EmojiGroup.travel),
  _emoji('✈️', 'Airplane', EmojiGroup.travel),
  _emoji('🚀', 'Rocket', EmojiGroup.travel),
  _emoji('🚁', 'Helicopter', EmojiGroup.travel),
  _emoji('🚢', 'Ship', EmojiGroup.travel),
  _emoji('🏠', 'House', EmojiGroup.travel),
  _emoji('🌴', 'Palm', EmojiGroup.travel),
  _emoji('⭐', 'Star', EmojiGroup.objects),
  _emoji('🌟', 'Glowing star', EmojiGroup.objects),
  _emoji('✨', 'Sparkles', EmojiGroup.objects),
  _emoji('🔥', 'Fire', EmojiGroup.objects),
  _emoji('💧', 'Droplet', EmojiGroup.objects),
  _emoji('🎈', 'Balloon', EmojiGroup.objects),
  _emoji('🎉', 'Party', EmojiGroup.objects),
  _emoji('🎊', 'Confetti', EmojiGroup.objects),
  _emoji('🎁', 'Gift', EmojiGroup.objects),
  _emoji('🏆', 'Trophy', EmojiGroup.objects),
  _emoji('⚽', 'Soccer', EmojiGroup.objects),
  _emoji('🎵', 'Note', EmojiGroup.objects),
  _emoji('📱', 'Phone', EmojiGroup.objects),
  _emoji('💡', 'Bulb', EmojiGroup.objects),
  _emoji('❤️', 'Red heart', EmojiGroup.symbols),
  _emoji('🧡', 'Orange heart', EmojiGroup.symbols),
  _emoji('💛', 'Yellow heart', EmojiGroup.symbols),
  _emoji('💚', 'Green heart', EmojiGroup.symbols),
  _emoji('💙', 'Blue heart', EmojiGroup.symbols),
  _emoji('💜', 'Purple heart', EmojiGroup.symbols),
  _emoji('🖤', 'Black heart', EmojiGroup.symbols),
  _emoji('💯', 'Hundred', EmojiGroup.symbols),
  _emoji('✅', 'Check', EmojiGroup.symbols),
  _emoji('❌', 'Cross', EmojiGroup.symbols),
  _emoji('⚠️', 'Warning', EmojiGroup.symbols),
  _emoji('🔴', 'Red circle', EmojiGroup.symbols),
  _emoji('🟢', 'Green circle', EmojiGroup.symbols),
];
