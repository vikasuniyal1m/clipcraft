import 'package:flutter/material.dart';
import 'package:flutter_starter_kit/core/ai/genkit_client.dart';
import 'package:flutter_starter_kit/core/ai/llm_repository.dart';
import 'package:flutter_starter_kit/core/api/api_result.dart';
import 'package:flutter_starter_kit/core/theme/app_theme.dart';
import 'package:flutter_starter_kit/features/editor/models/caption_cue.dart';
import 'package:flutter_starter_kit/features/editor/widgets/editor_ai_panel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('GenkitClient uses valid production model IDs and sanitizes prompts',
      () {
    expect(GenkitClient.modelCandidates, isNot(contains('gemini-3.5-flash')));
    expect(GenkitClient.modelCandidates, contains('gemini-2.5-flash'));

    final cleaned = GenkitClient.sanitizePromptInput(
      '  add\x00 captions\x07    please  ',
      maxLength: 20,
    );
    expect(cleaned, 'add  captions  pleas');
  });

  test('LlmRepository.suggestEditorAction falls back offline by keywords',
      () async {
    final repo = LlmRepository(flows: null);
    final result = await repo.suggestEditorAction('add captions to my video');
    expect(result, isA<Success>());
    final data = (result as Success).data;
    expect(data.action, 'autoCaption');
  });

  testWidgets('EditorAiPanel supports offline Ask AI and job cancellation',
      (tester) async {
    var cancelled = false;
    EditorAiAction? tapped;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: EditorAiPanel(
            languageCode: null,
            onLanguageChanged: (_) {},
            captionStyle: CaptionStyle.classic,
            onCaptionStyleChanged: (_) {},
            onClearCaptions: () {},
            onConfirm: () {},
            canLlm: false,
            onAction: (a) => tapped = a,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Ask AI'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Ask AI'));
    await tester.pump();
    expect(tapped, EditorAiAction.assistantChat);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: EditorAiPanel(
            languageCode: null,
            onLanguageChanged: (_) {},
            captionStyle: CaptionStyle.classic,
            onCaptionStyleChanged: (_) {},
            onClearCaptions: () {},
            onConfirm: () {},
            busyAction: EditorAiAction.assistantChat,
            onCancel: () => cancelled = true,
            onAction: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Cancel'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    expect(cancelled, isTrue);
  });
}
