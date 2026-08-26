import 'package:flutter/material.dart';
import 'package:flutter_starter_kit/core/theme/editor_home_theme.dart';
import 'package:flutter_starter_kit/features/editor/widgets/editor_audio_panel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Audio panel fits four actions on a narrow phone', (tester) async {
    late EditorAudioAction selected;
    selected = EditorAudioAction.music;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          extensions: const [EditorHomeTheme.dark],
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: 320,
              child: StatefulBuilder(
                builder: (context, setState) {
                  return EditorAudioPanel(
                    selected: selected,
                    onConfirm: () {},
                    onAction: (action) => setState(() => selected = action),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Music'), findsOneWidget);
    expect(find.text('Effects'), findsOneWidget);
    expect(find.text('Record'), findsOneWidget);
    expect(find.text('Extract Audio'), findsOneWidget);
    expect(find.text('Volume'), findsOneWidget);

    await tester.tap(find.text('Record'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(selected, EditorAudioAction.record);
  });
}
