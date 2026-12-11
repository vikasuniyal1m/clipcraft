// Device smoke for Ask AI + rewrite. Run:
// flutter run -t lib/genkit_smoke_main.dart -d <ios>
import 'package:flutter/widgets.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_starter_kit/core/ai/ask_ai_router.dart';
import 'package:flutter_starter_kit/core/ai/llm_repository.dart';
import 'package:flutter_starter_kit/core/api/api_result.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: '.env');

  final llm = LlmRepository();
  debugPrint('GenkitSmoke configured=${llm.isConfigured}');
  if (!llm.isConfigured) {
    debugPrint('GenkitSmoke FAIL: LLM not configured');
    return;
  }

  // 1) Ask AI router — keywords should hit without Gemini.
  for (final phrase in [
    'add captions',
    'remove silence',
    'hashtags for instagram',
  ]) {
    final r = await llm.suggestEditorAction(phrase);
    switch (r) {
      case Success(:final data):
        debugPrint('AskAI OK "$phrase" → ${data.action} (${data.detail})');
      case Failure(:final message, :final code):
        debugPrint('AskAI FAIL "$phrase" [$code] $message');
    }
  }

  // 2) Rewrite — many lines (old hard mismatch case).
  final lines = [
    for (var i = 1; i <= 15; i++) 'Caption line number $i about the vlog',
  ];
  final rewrite = await llm.rewriteHooks(lines);
  switch (rewrite) {
    case Success(:final data):
      debugPrint(
        'Rewrite OK count=${data.length} sample0=${data.first} '
        'sampleLast=${data.last}',
      );
      if (data.length != lines.length) {
        debugPrint('Rewrite FAIL length ${data.length} != ${lines.length}');
      } else {
        debugPrint('Rewrite PASS length match');
      }
    case Failure(:final message, :final code):
      debugPrint('Rewrite FAIL [$code] $message');
  }

  // 3) Keyword table sanity (no network).
  debugPrint(
    'Keyword table add captions → '
    '${routeAskAiByKeywords('add captions')?.action}',
  );
  debugPrint('GenkitSmoke DONE');
}
