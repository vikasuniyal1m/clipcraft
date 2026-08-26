import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_starter_kit/core/theme/editor_home_theme.dart';
import 'package:flutter_starter_kit/features/editor/providers/editor_provider.dart';
import 'package:flutter_starter_kit/features/editor/screens/editor_sound_effects_screen.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Effects browser lists categories, preview, and add', (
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
          theme: ThemeData(
            extensions: const [EditorHomeTheme.dark],
          ),
          home: const EditorSoundEffectsScreen(
            projectId: 'p1',
            playheadTimelineMs: 0,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Sound Effects'), findsOneWidget);
    expect(find.text('Whoosh'), findsWidgets);
    expect(find.text('Air Whoosh'), findsOneWidget);
    expect(find.byTooltip('Preview'), findsWidgets);
    expect(find.byTooltip('Add'), findsWidgets);

    await tester.tap(find.text('Impact'));
    await tester.pump();
    expect(find.text('Boom Hit'), findsOneWidget);
    expect(find.text('Air Whoosh'), findsNothing);
  });
}
