// Shared Genkit + Google AI client for ClipCraft LLM features.

import 'dart:async';
import 'dart:convert';

import 'package:genkit/genkit.dart';
import 'package:genkit_google_genai/genkit_google_genai.dart';

import '../api/api_result.dart';
import 'ai_env.dart';

/// Central Genkit instance (Gemini via `genkit_google_genai`).
///
/// Uses [AiEnv.llmApiKey] — same `.env` key as before. Model ids prefer
/// `-latest` aliases so Google can route to a live Flash SKU.
class GenkitClient {
  GenkitClient._(this._ai);

  /// Builds a client when [AiEnv.isLlmConfigured]; otherwise `null`.
  static GenkitClient? tryCreate() {
    if (!AiEnv.isLlmConfigured) return null;
    if (AiEnv.llmProvider != 'gemini') return null;
    return GenkitClient._(
      Genkit(
        plugins: [
          googleAI(apiKey: AiEnv.llmApiKey),
        ],
      ),
    );
  }

  final Genkit _ai;

  /// Underlying Genkit for [defineFlow] / advanced use.
  Genkit get ai => _ai;

  /// Strict per-request timeout so stalled AI calls never hang the editor.
  static const Duration requestTimeout = Duration(seconds: 20);

  /// Strips control characters, collapses runaway whitespace, and bounds prompt
  /// length before sending user-supplied text to an LLM.
  static String sanitizePromptInput(String raw, {int maxLength = 4000}) {
    final stripped = raw
        .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F\x7F]'), ' ')
        .replaceAll(RegExp(r'[ \t]{3,}'), '  ')
        .trim();
    if (stripped.length <= maxLength) return stripped;
    return stripped.substring(0, maxLength);
  }

  /// Preferred model then production fallbacks (404 / retired / 503 → next).
  static List<String> get modelCandidates {
    final preferred = AiEnv.llmModel;
    const fallbacks = <String>[
      'gemini-2.5-flash',
      'gemini-2.0-flash',
      'gemini-2.5-flash-lite',
      'gemini-flash-latest',
    ];
    return <String>[
      preferred,
      for (final m in fallbacks)
        if (m != preferred) m,
    ];
  }

  /// Runs [prompt] expecting a JSON object; tries each model until one works.
  Future<Result<Map<String, dynamic>>> generateJson(
    String prompt, {
    double temperature = 0.7,
  }) async {
    Failure<Map<String, dynamic>>? last;
    for (final model in modelCandidates) {
      final result = await _generateJsonOnce(
        prompt: prompt,
        model: model,
        temperature: temperature,
      );
      switch (result) {
        case Success():
          return result;
        case Failure(:final code):
          last = result;
          if (code == 'LLM_AUTH' ||
              code == 'LLM_TIMEOUT' ||
              code == 'LLM_NETWORK') {
            return result;
          }
          // 404 / busy / empty / parse → try next candidate.
          continue;
      }
    }
    return last ??
        const Failure(
          message: 'No working Gemini model found for this API key.',
          code: 'LLM_NOT_FOUND',
        );
  }

  Future<Result<Map<String, dynamic>>> _generateJsonOnce({
    required String prompt,
    required String model,
    double temperature = 0.7,
  }) async {
    final safePrompt = sanitizePromptInput(prompt, maxLength: 12000);
    if (safePrompt.isEmpty) {
      return const Failure(
        message: 'Prompt cannot be empty.',
        code: 'LLM_EMPTY_PROMPT',
      );
    }
    try {
      final response = await _ai
          .generate(
            model: googleAI.gemini(model),
            prompt: safePrompt,
            config: GeminiOptions(
              temperature: temperature,
              responseMimeType: 'application/json',
            ),
          )
          .timeout(requestTimeout);

      final err = response.error;
      if (err != null) {
        final detail = err.message.toLowerCase();
        return _failureFromModelMessage(model: model, detail: detail);
      }

      final finish = response.finishReason.value.toLowerCase();
      if (finish == 'blocked' || finish == 'failed') {
        return Failure(
          message: response.finishMessage?.trim().isNotEmpty == true
              ? response.finishMessage!.trim()
              : 'Gemini stopped ($finish) on $model.',
          code: finish == 'blocked' ? 'LLM_BLOCKED' : 'LLM_FAILED',
        );
      }

      final text = response.text.trim();
      if (text.isEmpty) {
        // High-demand / soft failures sometimes yield empty message + no throw.
        return Failure(
          message:
              'Empty response from Gemini on $model'
              '${response.finishMessage == null ? '' : ': ${response.finishMessage}'}.',
          code: 'LLM_EMPTY',
        );
      }
      final decoded = decodeJsonObject(text);
      if (decoded == null) {
        return const Failure(
          message: 'Could not parse AI JSON. Try again.',
          code: 'LLM_PARSE',
        );
      }
      return Success(decoded);
    } on TimeoutException {
      return const Failure(
        message: 'AI request timed out. Check your connection and try again.',
        code: 'LLM_TIMEOUT',
      );
    } catch (error) {
      return _failureFromModelMessage(
        model: model,
        detail: error.toString().toLowerCase(),
        raw: error.toString(),
      );
    }
  }

  static Failure<Map<String, dynamic>> _failureFromModelMessage({
    required String model,
    required String detail,
    String? raw,
  }) {
    if (detail.contains('401') ||
        detail.contains('403') ||
        detail.contains('api key') ||
        detail.contains('permission') ||
        detail.contains('unauthenticated')) {
      return const Failure(
        message: 'Gemini key was rejected. Check LLM_API_KEY.',
        code: 'LLM_AUTH',
      );
    }
    if (detail.contains('404') ||
        detail.contains('not found') ||
        detail.contains('no longer available') ||
        detail.contains('not supported') ||
        detail.contains('invalid model')) {
      return Failure(
        message: 'Gemini model not found ($model).',
        code: 'LLM_NOT_FOUND',
      );
    }
    if (detail.contains('503') ||
        detail.contains('high demand') ||
        detail.contains('unavailable') ||
        detail.contains('resource_exhausted') ||
        detail.contains('429')) {
      return Failure(
        message: 'Gemini busy on $model. Trying another model…',
        code: 'LLM_BUSY',
      );
    }
    if (detail.contains('timeout') || detail.contains('deadline')) {
      return const Failure(
        message: 'AI request timed out. Check your connection.',
        code: 'LLM_TIMEOUT',
      );
    }
    if (detail.contains('socket') ||
        detail.contains('network') ||
        detail.contains('connection')) {
      return const Failure(
        message: 'Could not reach Gemini. Check your connection.',
        code: 'LLM_NETWORK',
      );
    }
    return Failure(
      message: 'Genkit error on $model: ${raw ?? detail}',
      code: 'LLM_FAILED',
    );
  }

  /// Parses model text into a JSON map (strips ``` fences if present).
  static Map<String, dynamic>? decodeJsonObject(String text) {
    var cleaned = text.trim();
    if (cleaned.startsWith('```')) {
      cleaned = cleaned.replaceFirst(RegExp(r'^```(?:json)?\s*'), '');
      cleaned = cleaned.replaceFirst(RegExp(r'\s*```$'), '');
    }
    try {
      final decoded = jsonDecode(cleaned);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {
      final start = cleaned.indexOf('{');
      final end = cleaned.lastIndexOf('}');
      if (start >= 0 && end > start) {
        try {
          final decoded = jsonDecode(cleaned.substring(start, end + 1));
          if (decoded is Map<String, dynamic>) return decoded;
          if (decoded is Map) return Map<String, dynamic>.from(decoded);
        } catch (_) {}
      }
    }
    return null;
  }
}
