import 'package:flutter_starter_kit/features/editor/utils/featured_music_audio_factory.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('featured tone wav is a valid RIFF file matching duration', () {
    final bytes = buildFeaturedToneWav(2000, seed: 42);
    expect(String.fromCharCodes(bytes.sublist(0, 4)), 'RIFF');
    expect(bytes.length, greaterThan(44));
    // 16kHz mono 16-bit ≈ 32 bytes/ms + 44 header
    expect(bytes.length, closeTo(44 + 2000 * 32, 64));
  });

  test('different seeds produce different patterns', () {
    final a = buildFeaturedToneWav(800, seed: 1);
    final b = buildFeaturedToneWav(800, seed: 99);
    expect(a.length, b.length);
    expect(a, isNot(equals(b)));
  });
}
