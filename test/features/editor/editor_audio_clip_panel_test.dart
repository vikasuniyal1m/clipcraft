import 'package:flutter/material.dart';
import 'package:flutter_starter_kit/core/theme/editor_home_theme.dart';
import 'package:flutter_starter_kit/features/editor/widgets/editor_audio_clip_panel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Audio clip panel shows all edit actions', (tester) async {
    EditorAudioClipAction? tapped;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          extensions: const [EditorHomeTheme.dark],
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 360,
              child: EditorAudioClipPanel(
                onConfirm: () {},
                onAction: (action) => tapped = action,
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Volume'));
    await tester.pump();
    expect(tapped, EditorAudioClipAction.volume);

    for (final label in [
      'Trim',
      'Split',
      'Fade',
      'Speed',
      'Tone',
      'Replace',
      'Duplicate',
      'Delete',
    ]) {
      await tester.scrollUntilVisible(find.text(label), 80);
      expect(find.text(label), findsOneWidget);
    }
  });
}
