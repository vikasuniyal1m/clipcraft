import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_starter_kit/core/theme/app_theme.dart';
import 'package:flutter_starter_kit/features/editor/models/caption_cue.dart';
import 'package:flutter_starter_kit/features/editor/widgets/editor_ai_panel.dart';
import 'package:flutter_starter_kit/features/editor/widgets/editor_playback_bar.dart';
import 'package:flutter_starter_kit/features/editor/widgets/editor_tool_panel_shell.dart';
import 'package:flutter_starter_kit/features/editor/widgets/editor_top_bar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget wrap(Widget child) {
    return ProviderScope(
      child: MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(body: child),
      ),
    );
  }

  testWidgets('EditorAiPanel inside compact dock never overflows',
      (tester) async {
    await tester.pumpWidget(
      wrap(
        Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: EditorAiPanel(
              languageCode: null,
              onLanguageChanged: (_) {},
              captionStyle: CaptionStyle.classic,
              onCaptionStyleChanged: (_) {},
              onClearCaptions: () {},
              onConfirm: () {},
              onAction: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('EditorDockColumn preserves timeline height under tall panel',
      (tester) async {
    const timelineKey = ValueKey('timeline-slot');
    await tester.pumpWidget(
      wrap(
        SizedBox(
          height: 220,
          child: EditorDockColumn(
            panel: EditorToolPanelShell(
              title: 'Panel',
              height: 260,
              onConfirm: () {},
              child: const SizedBox.expand(),
            ),
            timeline: const SizedBox.expand(key: timelineKey),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final timelineSize = tester.getSize(find.byKey(timelineKey));
    expect(timelineSize.height, greaterThanOrEqualTo(80));
  });

  testWidgets('EditorTopBar and EditorPlaybackBar expose >=44dp icon targets',
      (tester) async {
    await tester.pumpWidget(
      wrap(
        Column(
          children: [
            EditorTopBar(
              projectName: 'Demo',
              canExport: true,
              canUndo: true,
              canRedo: true,
              onBack: () {},
              onExport: () {},
              onUndo: () {},
              onRedo: () {},
            ),
            EditorPlaybackBar(
              immersivePreview: true,
              onToggleImmersivePreview: () {},
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();

    final backSize = tester.getSize(find.byTooltip('Back'));
    final playSize = tester.getSize(find.byTooltip('Play'));
    expect(backSize.width, greaterThanOrEqualTo(44));
    expect(backSize.height, greaterThanOrEqualTo(44));
    expect(playSize.width, greaterThanOrEqualTo(44));
    expect(playSize.height, greaterThanOrEqualTo(44));
  });
}
