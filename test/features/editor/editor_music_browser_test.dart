import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_starter_kit/core/theme/editor_home_theme.dart';
import 'package:flutter_starter_kit/features/editor/providers/editor_provider.dart';
import 'package:flutter_starter_kit/features/editor/screens/editor_music_browser_screen.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Music browser lists songs, search empty, and select', (
    tester,
  ) async {
    final project = EditorProject.create(
      id: 'p1',
      name: 'Demo',
      canvasPreset: CanvasPreset.fit,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          editorProjectProvider('p1').overrideWith((ref) async => project),
        ],
        child: MaterialApp(
          theme: ThemeData(extensions: const [EditorHomeTheme.dark]),
          home: const EditorMusicBrowserScreen(projectId: 'p1'),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Search music'), findsOneWidget);
    expect(find.text('Hot'), findsOneWidget);
    expect(find.text('Sunshine And Lollipops'), findsOneWidget);
    expect(find.byTooltip('Preview'), findsWidgets);
    expect(find.byTooltip('Add'), findsWidgets);

    await tester.tap(find.text('Sunshine And Lollipops'));
    await tester.pump();
    expect(tester.takeException(), isNull);

    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pump();
    expect(find.text('No songs match your search'), findsOneWidget);
  });
}
