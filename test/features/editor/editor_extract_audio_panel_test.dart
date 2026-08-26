import 'package:flutter/material.dart';
import 'package:flutter_starter_kit/core/theme/editor_home_theme.dart';
import 'package:flutter_starter_kit/features/editor/widgets/editor_extract_audio_panel.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Extract panel lists clips and extracts the selection', (
    tester,
  ) async {
    var extracted = false;
    const clip = VideoClip(
      id: 'c1',
      sourcePath: '/tmp/a.mp4',
      sourceDurationMs: 4000,
      originalFileName: 'Take 1.mp4',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          extensions: const [EditorHomeTheme.dark],
        ),
        home: Scaffold(
          body: EditorExtractAudioPanel(
            clips: const [clip],
            selectedClipId: clip.id,
            onSelectClip: (_) {},
            onExtract: () => extracted = true,
            onConfirm: () {},
            onBack: () {},
          ),
        ),
      ),
    );

    expect(find.text('Extract Audio'), findsOneWidget);
    expect(find.text('Take 1.mp4'), findsOneWidget);
    expect(find.text('Extract'), findsOneWidget);

    await tester.tap(find.text('Extract'));
    await tester.pump();
    expect(extracted, isTrue);
  });

  testWidgets('Extract panel shows empty and error states', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          extensions: const [EditorHomeTheme.dark],
        ),
        home: Scaffold(
          body: EditorExtractAudioPanel(
            clips: const [],
            selectedClipId: null,
            onSelectClip: (_) {},
            onExtract: _noop,
            onConfirm: _noop,
            onBack: _noop,
          ),
        ),
      ),
    );
    expect(find.text('Add a video first'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          extensions: const [EditorHomeTheme.dark],
        ),
        home: Scaffold(
          body: EditorExtractAudioPanel(
            clips: const [
              VideoClip(
                id: 'c1',
                sourcePath: '/tmp/a.mp4',
                sourceDurationMs: 4000,
              ),
            ],
            selectedClipId: 'c1',
            onSelectClip: (_) {},
            onExtract: () {},
            onConfirm: () {},
            onBack: () {},
            extracting: true,
            progress: 0.4,
            errorMessage: 'Could not extract audio from this video.',
          ),
        ),
      ),
    );
    expect(find.text('Extracting…'), findsOneWidget);
    expect(
      find.text('Could not extract audio from this video.'),
      findsOneWidget,
    );
  });
}

void _noop() {}
