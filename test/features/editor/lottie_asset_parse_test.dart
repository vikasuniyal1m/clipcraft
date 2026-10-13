// Guards the bundled Lottie animations against becoming invalid JSON or
// schema — a successful app build only proves the files are valid UTF-8
// inside the APK, not that the lottie package's bodymovin parser accepts
// their contents.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

import 'package:flutter_starter_kit/features/editor/data/lottie_catalog.dart';

void main() {
  for (final def in kLottieStickerCatalog) {
    test('${def.id} parses as a valid Lottie composition', () async {
      final file = File(def.assetPath);
      expect(file.existsSync(), isTrue, reason: '${def.assetPath} missing');
      final bytes = await file.readAsBytes();
      final composition = await LottieComposition.fromBytes(bytes);
      expect(composition.durationFrames, greaterThan(0));
    });
  }
}
