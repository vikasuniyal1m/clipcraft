// Named Genkit flows for ClipCraft LLM jobs (share, rewrite, story, …).

import 'dart:math' as math;

import 'package:genkit/genkit.dart';

import '../api/api_result.dart';
import 'ask_ai_router.dart';
import 'caption_share_pack.dart';
import 'genkit_client.dart';

/// Input / output maps keep flows runnable without schemantic codegen.
typedef _Json = Map<String, dynamic>;

/// Registers and runs ClipCraft AI flows on a [GenkitClient].
class ClipCraftAiFlows {
  /// Creates flows bound to [client].
  ClipCraftAiFlows(this._client) {
    final ai = _client.ai;
    _sharePack = ai.defineFlow<_Json, _Json, void, void>(
      name: 'clipcraftSharePack',
      fn: (input, _) async => _runSharePack(input),
    );
    _rewriteHooks = ai.defineFlow<_Json, _Json, void, void>(
      name: 'clipcraftRewriteHooks',
      fn: (input, _) async => _runRewriteHooks(input),
    );
    _suggestAction = ai.defineFlow<_Json, _Json, void, void>(
      name: 'clipcraftSuggestEditorAction',
      fn: (input, _) async => _runSuggestAction(input),
    );
    _storyFromPhotos = ai.defineFlow<_Json, _Json, void, void>(
      name: 'clipcraftStoryFromPhotos',
      fn: (input, _) async => _runStoryFromPhotos(input),
    );
    _translateLines = ai.defineFlow<_Json, _Json, void, void>(
      name: 'clipcraftTranslateLines',
      fn: (input, _) async => _runTranslateLines(input),
    );
  }

  final GenkitClient _client;

  late final Flow<_Json, _Json, void, void> _sharePack;
  late final Flow<_Json, _Json, void, void> _rewriteHooks;
  late final Flow<_Json, _Json, void, void> _suggestAction;
  late final Flow<_Json, _Json, void, void> _storyFromPhotos;
  late final Flow<_Json, _Json, void, void> _translateLines;

  Future<Result<CaptionSharePack>> sharePack({
    required String transcript,
    String? languageCode,
  }) async {
    try {
      final out = await _sharePack.call({
        'transcript': transcript,
        'languageCode': languageCode,
      });
      return _packFromFlow(out);
    } catch (e) {
      return Failure(message: e.toString(), code: 'FLOW_SHARE');
    }
  }

  Future<Result<List<String>>> rewriteHooks(List<String> lines) async {
    try {
      return await _mapLinesInBatches(
        lines: lines,
        runChunk: (chunk) => _rewriteHooks.call({'lines': chunk}),
      );
    } catch (e) {
      return Failure(message: e.toString(), code: 'FLOW_REWRITE');
    }
  }

  Future<Result<({String action, String detail})>> suggestEditorAction(
    String userMessage,
  ) async {
    // Prefer keywords when the request clearly names a tool — avoids random
    // Gemini picks for simple phrases like "add captions".
    final local = routeAskAiByKeywords(userMessage);
    if (local != null) {
      return Success((action: local.action, detail: local.detail));
    }
    try {
      final out = await _suggestAction.call({'message': userMessage});
      final routed = resolveAskAiRoute(
        userMessage: userMessage,
        modelAction: out['action']?.toString(),
        modelDetail: out['detail']?.toString() ?? '',
      );
      return Success((action: routed.action, detail: routed.detail));
    } catch (e) {
      final fallback = routeAskAiByKeywords(userMessage);
      if (fallback != null) {
        return Success((action: fallback.action, detail: fallback.detail));
      }
      return Failure(message: e.toString(), code: 'FLOW_SUGGEST');
    }
  }

  Future<Result<CaptionSharePack>> storyFromPhotos({
    required List<String> photoHints,
  }) async {
    try {
      final out = await _storyFromPhotos.call({'hints': photoHints});
      return _packFromFlow(out);
    } catch (e) {
      return Failure(message: e.toString(), code: 'FLOW_STORY');
    }
  }

  Future<Result<List<String>>> translateLines({
    required List<String> lines,
    required String languageCode,
  }) async {
    try {
      return await _mapLinesInBatches(
        lines: lines,
        runChunk: (chunk) => _translateLines.call({
          'lines': chunk,
          'languageCode': languageCode,
        }),
      );
    } catch (e) {
      return Failure(message: e.toString(), code: 'FLOW_TRANSLATE');
    }
  }

  Future<_Json> _runSharePack(_Json input) async {
    final cleaned = (input['transcript'] as String? ?? '').trim();
    if (cleaned.isEmpty) {
      throw StateError('Add Auto Captions first so AI can read the speech.');
    }
    final languageCode = input['languageCode'] as String?;
    final langHint = languageCode == null || languageCode.isEmpty
        ? 'Match the transcript language.'
        : 'Write in language code "$languageCode".';
    final prompt = '''
You are a short-form video copywriter for Reels/Shorts/TikTok.
$langHint
From this transcript, return ONLY JSON with keys:
title (max 60 chars), description (1-2 sentences), hashtags (array of 5-8 tags),
hook (one punchy opening line), cta (short call to action).

Transcript:
"""
$cleaned
"""
''';
    return _requireJson(prompt);
  }

  Future<_Json> _runRewriteHooks(_Json input) async {
    final raw = input['lines'];
    final cleaned = <String>[
      if (raw is List)
        for (final line in raw)
          if (line.toString().trim().isNotEmpty) line.toString().trim(),
    ];
    if (cleaned.isEmpty) {
      throw StateError('No captions to rewrite.');
    }
    final n = cleaned.length;
    final prompt = '''
Rewrite each caption for vertical video — shorter, punchier, same meaning.
CRITICAL: return JSON with key "lines" as an array of EXACTLY $n strings
(same order, one rewrite per input line). No extra lines. No missing lines.

Input ($n lines):
${cleaned.asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('\n')}
''';
    return _requireJson(prompt, temperature: 0.3);
  }

  Future<_Json> _runSuggestAction(_Json input) async {
    final cleaned = (input['message'] as String? ?? '').trim();
    if (cleaned.isEmpty) {
      throw StateError('Type what you want to do.');
    }
    final prompt = '''
You are ClipCraft's video editor command router — NOT a chatbot.
Pick exactly ONE tool id that best performs the user's edit request.

Tools (id → when to use):
- autoCaption → make / add / generate on-screen captions or subtitles from speech
- aiCut → remove silence, dead air, long pauses, jump-cut talking-head
- sceneCut → split wherever the camera / scene changes
- beatSync → split or cut on music beats / BPM
- highlightReel → keep only the best / highlight moments
- sharePack → write social title, description, hashtags for posting
- rewriteHooks → rewrite existing caption lines to be punchier
- translateCaptions → translate existing captions to another language
- aiVoice → generate spoken voiceover / TTS from captions
- unknown → only if none of the tools above can do it

Examples:
User: "add captions" → {"action":"autoCaption","detail":"Transcribing speech to captions"}
User: "remove silence" → {"action":"aiCut","detail":"Cutting silent gaps"}
User: "split on beats" → {"action":"beatSync","detail":"Cutting on music beats"}
User: "hashtags for instagram" → {"action":"sharePack","detail":"Writing share copy"}
User: "make captions hindi" → {"action":"translateCaptions","detail":"Translating captions"}

Return ONLY JSON: {"action":"<id>","detail":"short what you will do"}.
Do not invent new action ids. Do not explain outside JSON.

User: "$cleaned"
''';
    return _requireJson(prompt, temperature: 0.1);
  }

  Future<_Json> _runStoryFromPhotos(_Json input) async {
    final raw = input['hints'];
    final cleaned = <String>[
      if (raw is List)
        for (final h in raw)
          if (h.toString().trim().isNotEmpty) h.toString().trim(),
    ];
    if (cleaned.isEmpty) {
      throw StateError('Add photos or captions first.');
    }
    final prompt = '''
You write short social stories for photo collages / carousels.
From these photo labels/captions, return ONLY JSON with keys:
title, description, hashtags (array), hook, cta.

Photos:
${cleaned.asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('\n')}
''';
    return _requireJson(prompt);
  }

  Future<_Json> _runTranslateLines(_Json input) async {
    final languageCode = (input['languageCode'] as String? ?? '').trim();
    final raw = input['lines'];
    final cleaned = <String>[
      if (raw is List)
        for (final line in raw)
          if (line.toString().trim().isNotEmpty) line.toString().trim(),
    ];
    if (cleaned.isEmpty) {
      throw StateError('No captions to translate.');
    }
    if (languageCode.isEmpty) {
      throw StateError('Pick a language first.');
    }
    final n = cleaned.length;
    final prompt = '''
Translate each caption to language code "$languageCode".
Keep length suitable for on-screen captions.
CRITICAL: return JSON with key "lines" as an array of EXACTLY $n strings
(same order). No extra lines. No missing lines.

Input ($n lines):
${cleaned.asMap().entries.map((e) => '${e.key + 1}. ${e.value}').join('\n')}
''';
    return _requireJson(prompt, temperature: 0.2);
  }

  Future<_Json> _requireJson(
    String prompt, {
    double temperature = 0.7,
  }) async {
    final result =
        await _client.generateJson(prompt, temperature: temperature);
    switch (result) {
      case Failure(:final message):
        throw StateError(message);
      case Success(:final data):
        return data;
    }
  }

  Result<CaptionSharePack> _packFromFlow(_Json data) {
    final pack = CaptionSharePack.fromJson(data);
    final usable = pack.title.isNotEmpty ||
        pack.description.isNotEmpty ||
        pack.hook.isNotEmpty ||
        pack.cta.isNotEmpty ||
        pack.hashtags.isNotEmpty;
    if (!usable) {
      return const Failure(
        message: 'AI did not return usable copy. Try again.',
        code: 'LLM_EMPTY',
      );
    }
    return Success(pack);
  }

  static const _lineBatchSize = 10;

  /// Rewrites/translates in small batches so Flash models keep line counts.
  Future<Result<List<String>>> _mapLinesInBatches({
    required List<String> lines,
    required Future<_Json> Function(List<String> chunk) runChunk,
  }) async {
    final nonEmptyIndexes = <int>[
      for (var i = 0; i < lines.length; i++)
        if (lines[i].trim().isNotEmpty) i,
    ];
    if (nonEmptyIndexes.isEmpty) {
      return const Failure(
        message: 'No captions to process.',
        code: 'LLM_EMPTY',
      );
    }

    final rewritten = <String>[];
    for (var start = 0; start < nonEmptyIndexes.length; start += _lineBatchSize) {
      final end = math.min(start + _lineBatchSize, nonEmptyIndexes.length);
      final chunk = [
        for (var i = start; i < end; i++) lines[nonEmptyIndexes[i]].trim(),
      ];
      final out = await runChunk(chunk);
      final mapped = _extractLinesSoft(out, expected: chunk.length);
      if (mapped.isEmpty) {
        return const Failure(
          message: 'AI returned no caption lines. Try again.',
          code: 'LLM_EMPTY',
        );
      }
      // Soft align: pad with originals / trim extras — never hard-fail count.
      for (var i = 0; i < chunk.length; i++) {
        final ai = i < mapped.length ? mapped[i].trim() : '';
        rewritten.add(ai.isEmpty ? chunk[i] : ai);
      }
    }

    final next = List<String>.from(lines);
    for (var i = 0; i < nonEmptyIndexes.length; i++) {
      next[nonEmptyIndexes[i]] = rewritten[i];
    }
    return Success(next);
  }

  /// Pulls a string list from model JSON even when shape is messy.
  List<String> _extractLinesSoft(_Json data, {required int expected}) {
    final raw = data['lines'] ?? data['captions'] ?? data['text'];
    if (raw is List) {
      return [for (final item in raw) item.toString().trim()];
    }
    if (raw is String && raw.trim().isNotEmpty) {
      final parts = raw
          .split(RegExp(r'\r?\n'))
          .map((e) => e.replaceFirst(RegExp(r'^\s*\d+[.)]\s*'), '').trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (parts.isNotEmpty) return parts;
    }
    // Sometimes the model returns {"0":"…","1":"…"} 
    if (expected > 0) {
      final indexed = <String>[];
      for (var i = 0; i < expected; i++) {
        final v = data['$i'] ?? data['line$i'];
        if (v == null) break;
        indexed.add(v.toString().trim());
      }
      if (indexed.length == expected) return indexed;
    }
    return const [];
  }
}

