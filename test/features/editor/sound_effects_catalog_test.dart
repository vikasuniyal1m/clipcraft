import 'package:flutter_starter_kit/features/editor/models/sound_effects_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('All category returns the full catalog', () {
    expect(
      SoundEffectsCatalog.filter().length,
      SoundEffectsCatalog.effects.length,
    );
  });

  test('category chips filter effects', () {
    final whoosh = SoundEffectsCatalog.filter(category: 'Whoosh');
    expect(whoosh, hasLength(2));
    expect(whoosh.first.title, 'Air Whoosh');
  });

  test('search matches title and returns empty when nothing hits', () {
    final hits = SoundEffectsCatalog.filter(query: 'boom');
    expect(hits, hasLength(1));
    expect(hits.first.title, 'Boom Hit');
    expect(SoundEffectsCatalog.filter(query: 'zzzz'), isEmpty);
  });
}
