// Guards the hardcoded `_kNormalBlendModeIndex` in freestyle_project.dart
// (can't reference BlendMode.srcOver.index in that file's const default
// parameter, so the index is pinned to dart:ui's enum order instead) —
// this fails loudly if a future Flutter SDK ever reorders BlendMode.

import 'dart:ui';

import 'package:flutter_starter_kit/features/collage/models/freestyle_project.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('FreestyleItem default blend mode is BlendMode.srcOver', () {
    const item = FreestyleItem(
      id: 0,
      imagePath: 'x.png',
      cx: 0.5,
      cy: 0.5,
      zIndex: 0,
    );
    expect(item.blendMode, BlendMode.srcOver);
  });
}
