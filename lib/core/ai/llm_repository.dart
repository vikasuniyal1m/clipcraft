// ClipCraft LLM API — Genkit flows only (Ask AI, share, story, translate).

import '../api/api_result.dart';
import 'ai_env.dart';
import 'caption_share_pack.dart';
import 'genkit_client.dart';
import 'genkit_flows.dart';

/// Calls Gemini through Genkit flows for structured video / collage copy.
class LlmRepository {
  /// Creates a [LlmRepository], wiring Genkit when [AiEnv.llmApiKey] is set.
  LlmRepository({GenkitClient? client, this._flows})
      : _client = client ?? GenkitClient.tryCreate();

  final GenkitClient? _client;
  ClipCraftAiFlows? _flows;

  ClipCraftAiFlows? get _aiFlows {
    final existing = _flows;
    if (existing != null) return existing;
    final client = _client;
    if (client == null) return null;
    final created = ClipCraftAiFlows(client);
    _flows = created;
    return created;
  }

  /// True when Genkit + Gemini key are ready.
  bool get isConfigured =>
      AiEnv.isLlmConfigured &&
      AiEnv.llmProvider == 'gemini' &&
      _client != null;

  static const _notConfiguredMessage =
      'Add LLM_API_KEY in .env (Gemini) and run flutter pub get '
      '(Genkit). Then full-restart the app.';

  /// Builds a social share pack from [transcript].
  Future<Result<CaptionSharePack>> generateSharePack({
    required String transcript,
    String? languageCode,
  }) async {
    final flows = _aiFlows;
    if (flows == null) {
      return const Failure(
        message: _notConfiguredMessage,
        code: 'LLM_NOT_CONFIGURED',
      );
    }
    return flows.sharePack(
      transcript: transcript,
      languageCode: languageCode,
    );
  }

  /// Rewrites [lines] into shorter, punchier on-screen hooks (same count).
  Future<Result<List<String>>> rewriteHooks(List<String> lines) async {
    final flows = _aiFlows;
    if (flows == null) {
      return const Failure(
        message: _notConfiguredMessage,
        code: 'LLM_NOT_CONFIGURED',
      );
    }
    return flows.rewriteHooks(lines);
  }

  /// Maps a short chat request to an editor action id.
  Future<Result<({String action, String detail})>> suggestEditorAction(
    String userMessage,
  ) async {
    final flows = _aiFlows;
    if (flows == null) {
      return const Failure(
        message: _notConfiguredMessage,
        code: 'LLM_NOT_CONFIGURED',
      );
    }
    return flows.suggestEditorAction(userMessage);
  }

  /// Story pack from photo labels / cell captions (collage / multi-photo).
  Future<Result<CaptionSharePack>> generateStoryFromPhotos({
    required List<String> photoHints,
  }) async {
    final flows = _aiFlows;
    if (flows == null) {
      return const Failure(
        message: _notConfiguredMessage,
        code: 'LLM_NOT_CONFIGURED',
      );
    }
    return flows.storyFromPhotos(photoHints: photoHints);
  }

  /// Translates [lines] to [languageCode] (same count).
  Future<Result<List<String>>> translateLines({
    required List<String> lines,
    required String languageCode,
  }) async {
    final flows = _aiFlows;
    if (flows == null) {
      return const Failure(
        message: _notConfiguredMessage,
        code: 'LLM_NOT_CONFIGURED',
      );
    }
    return flows.translateLines(
      lines: lines,
      languageCode: languageCode,
    );
  }
}
