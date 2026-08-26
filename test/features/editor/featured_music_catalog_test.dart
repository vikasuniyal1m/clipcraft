import 'package:flutter_starter_kit/features/editor/models/featured_music_catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Hot category returns the full catalog', () {
    expect(
      FeaturedMusicCatalog.filter().length,
      FeaturedMusicCatalog.songs.length,
    );
  });

  test('category chips filter songs', () {
    final cinematic = FeaturedMusicCatalog.filter(category: 'Cinematic');
    expect(cinematic, hasLength(1));
    expect(cinematic.first.title, 'Shock The World');
  });

  test('search matches title and returns empty when nothing hits', () {
    final hits = FeaturedMusicCatalog.filter(query: 'heart');
    expect(hits, hasLength(1));
    expect(hits.first.title, 'Heart Beats');

    expect(FeaturedMusicCatalog.filter(query: 'zzzz'), isEmpty);
  });
}
