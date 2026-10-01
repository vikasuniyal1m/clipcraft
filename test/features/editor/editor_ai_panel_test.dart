import 'package:flutter/material.dart';
import 'package:flutter_starter_kit/core/theme/editor_home_theme.dart';
import 'package:flutter_starter_kit/features/editor/models/caption_cue.dart';
import 'package:flutter_starter_kit/features/editor/widgets/editor_ai_panel.dart';
import 'package:flutter_starter_kit/features/editor/widgets/editor_tool_action_tile.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {required Size size}) {
  return MaterialApp(
    theme: ThemeData(extensions: const [EditorHomeTheme.dark]),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: child,
        ),
      ),
    ),
  );
}

EditorAiPanel _panel({
  EditorAiAction? busyAction,
  int captionCount = 0,
  String? statusMessage,
  String? errorMessage,
}) {
  return EditorAiPanel(
    onConfirm: () {},
    onAction: (_) {},
    languageCode: null,
    onLanguageChanged: (_) {},
    captionStyle: CaptionStyle.classic,
    onCaptionStyleChanged: (_) {},
    onClearCaptions: () {},
    captionCount: captionCount,
    busyAction: busyAction,
    progress: 0.5,
    statusMessage: statusMessage,
    errorMessage: errorMessage,
  );
}

void main() {
  group('EditorAiPanel layout', () {
    testWidgets('renders without overflow at full height', (tester) async {
      await tester.pumpWidget(
        _host(_panel(), size: const Size(360, 300)),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Auto Caption'), findsOneWidget);
      expect(find.text('AI Cut'), findsOneWidget);
    });

    testWidgets('renders without overflow when squeezed short', (tester) async {
      await tester.pumpWidget(
        _host(_panel(), size: const Size(320, 150)),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders without overflow while busy with status and error',
        (tester) async {
      await tester.pumpWidget(
        _host(
          _panel(
            busyAction: EditorAiAction.autoCaption,
            captionCount: 12,
            statusMessage: 'Listening to your video…',
            errorMessage: '1 of 3 parts failed: speech service is busy',
          ),
          size: const Size(320, 170),
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows caption count and clear action once captions exist',
        (tester) async {
      await tester.pumpWidget(
        _host(_panel(captionCount: 7), size: const Size(360, 300)),
      );

      expect(find.text('7 captions on timeline'), findsOneWidget);
      expect(find.text('Clear'), findsOneWidget);
      expect(find.text('Redo Captions'), findsOneWidget);
    });
  });

  group('EditorToolActionTile', () {
    testWidgets('shrinks its icon instead of overflowing', (tester) async {
      await tester.pumpWidget(
        _host(
          EditorToolActionTile(
            label: 'Auto Caption',
            icon: Icons.closed_caption_rounded,
            color: const Color(0xFF3366FF),
            iconSize: 44,
            showAddBadge: false,
            onTap: () {},
          ),
          // Deliberately shorter than icon + gap + label.
          size: const Size(160, 56),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Auto Caption'), findsOneWidget);
    });
  });
}
