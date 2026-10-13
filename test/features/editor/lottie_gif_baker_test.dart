// Verifies LottieGifBaker actually produces a multi-frame animated GIF —
// a silent 1-frame "animation" would defeat the whole point of baking
// Lottie into a format ffmpeg can loop-overlay.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:flutter_starter_kit/features/editor/data/lottie_catalog.dart';
import 'package:flutter_starter_kit/features/editor/utils/lottie_gif_baker.dart';

void main() {
  // No path_provider plugin implementation exists under `flutter test` —
  // stand in with the real OS temp dir, same as the actual app gets.
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (call) async {
    if (call.method == 'getTemporaryDirectory') {
      return Directory.systemTemp.path;
    }
    return null;
  });

  for (final def in kLottieStickerCatalog) {
    testWidgets('${def.id} bakes to a multi-frame animated GIF', (
      tester,
    ) async {
      // picture.toImage()/toByteData() inside LottieGifBaker complete via a
      // real native-thread callback, which testWidgets' fake-clock zone
      // never pumps on its own — runAsync lets real async work resolve.
      await tester.runAsync(() async {
        final path = await LottieGifBaker.bakeAsset(def.assetPath);
        final decoded = await img.decodeGifFile(path);
        expect(decoded, isNotNull, reason: '$path did not decode as a GIF');
        expect(decoded!.frames.length, greaterThan(1));
      });
    });
  }
}
