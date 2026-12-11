// Deterministic Ask AI routing — normalize model ids + keyword fallback.

/// Result of mapping a chat request to a ClipCraft AI tool id.
typedef AskAiRoute = ({String action, String detail, bool fromKeywords});

/// Known editor tool ids Ask AI may return.
const askAiActionIds = <String>{
  'autoCaption',
  'aiCut',
  'sceneCut',
  'beatSync',
  'highlightReel',
  'sharePack',
  'rewriteHooks',
  'translateCaptions',
  'aiVoice',
};

/// Normalizes messy model output (`auto_caption`, `Auto Caption`, …) to an id.
String? normalizeAskAiAction(String? raw) {
  if (raw == null) return null;
  final cleaned = raw.trim();
  if (cleaned.isEmpty) return null;
  final compact = cleaned
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '');
  const aliases = <String, String>{
    'autocaption': 'autoCaption',
    'caption': 'autoCaption',
    'captions': 'autoCaption',
    'subtitles': 'autoCaption',
    'subtitle': 'autoCaption',
    'transcribe': 'autoCaption',
    'transcription': 'autoCaption',
    'whisper': 'autoCaption',
    'aicut': 'aiCut',
    'silence': 'aiCut',
    'removesilence': 'aiCut',
    'cutsilence': 'aiCut',
    'jumpcut': 'aiCut',
    'scenecut': 'sceneCut',
    'scenes': 'sceneCut',
    'scenedetect': 'sceneCut',
    'beatsync': 'beatSync',
    'beats': 'beatSync',
    'musiccut': 'beatSync',
    'highlightreel': 'highlightReel',
    'highlights': 'highlightReel',
    'highlight': 'highlightReel',
    'bestparts': 'highlightReel',
    'sharepack': 'sharePack',
    'share': 'sharePack',
    'hashtags': 'sharePack',
    'title': 'sharePack',
    'description': 'sharePack',
    'rewritehooks': 'rewriteHooks',
    'rewrite': 'rewriteHooks',
    'hooks': 'rewriteHooks',
    'translatecaptions': 'translateCaptions',
    'translate': 'translateCaptions',
    'translation': 'translateCaptions',
    'aivoice': 'aiVoice',
    'voice': 'aiVoice',
    'tts': 'aiVoice',
    'voiceover': 'aiVoice',
    'unknown': 'unknown',
  };
  final mapped = aliases[compact];
  if (mapped != null) return mapped;
  // Already a canonical id?
  for (final id in askAiActionIds) {
    if (id.toLowerCase() == cleaned.toLowerCase()) return id;
  }
  return null;
}

/// Fast local router when the model is unsure or offline-ish.
AskAiRoute? routeAskAiByKeywords(String userMessage) {
  final m = userMessage.toLowerCase();
  bool has(List<String> words) => words.any(m.contains);

  if (has([
        'caption',
        'subtitle',
        'transcri',
        'speech to text',
        'speech-to-text',
        'karaok',
      ])) {
    return (
      action: 'autoCaption',
      detail: 'Adding captions from speech',
      fromKeywords: true,
    );
  }
  if (has([
        'silence',
        'dead air',
        'remove pause',
        'remove pauses',
        'umms',
        'uhh',
        'jump cut',
        'jumpcut',
      ])) {
    return (
      action: 'aiCut',
      detail: 'Cutting silent gaps',
      fromKeywords: true,
    );
  }
  if (has(['scene change', 'scene cut', 'split scene', 'new scene', 'shot change'])) {
    return (
      action: 'sceneCut',
      detail: 'Splitting on scene changes',
      fromKeywords: true,
    );
  }
  if (has(['beat', 'bpm', 'music cut', 'on the beat', 'sync to music'])) {
    return (
      action: 'beatSync',
      detail: 'Splitting on music beats',
      fromKeywords: true,
    );
  }
  if (has(['highlight', 'best part', 'best bits', 'reel of', 'top moments'])) {
    return (
      action: 'highlightReel',
      detail: 'Keeping highlight moments',
      fromKeywords: true,
    );
  }
  if (has([
        'hashtag',
        'share copy',
        'share pack',
        'title and description',
        'write a title',
        'post description',
        'instagram caption',
      ])) {
    return (
      action: 'sharePack',
      detail: 'Writing title, description & hashtags',
      fromKeywords: true,
    );
  }
  if (has(['rewrite', 'punchier', 'hook', 'shorter caption', 'better caption'])) {
    return (
      action: 'rewriteHooks',
      detail: 'Rewriting caption hooks',
      fromKeywords: true,
    );
  }
  if (has(['translate', 'hindi', 'spanish', 'french', 'in english', 'to english'])) {
    return (
      action: 'translateCaptions',
      detail: 'Translating captions',
      fromKeywords: true,
    );
  }
  if (has(['voice over', 'voiceover', 'tts', 'ai voice', 'speak the', 'narrat'])) {
    return (
      action: 'aiVoice',
      detail: 'Generating AI voiceover',
      fromKeywords: true,
    );
  }
  return null;
}

/// Picks a final route from model output + optional keyword fallback.
AskAiRoute resolveAskAiRoute({
  required String userMessage,
  required String? modelAction,
  required String modelDetail,
}) {
  final normalized = normalizeAskAiAction(modelAction);
  if (normalized != null &&
      normalized != 'unknown' &&
      askAiActionIds.contains(normalized)) {
    return (
      action: normalized,
      detail: modelDetail.trim().isEmpty
          ? 'Running $normalized'
          : modelDetail.trim(),
      fromKeywords: false,
    );
  }
  final local = routeAskAiByKeywords(userMessage);
  if (local != null) return local;
  return (
    action: 'unknown',
    detail: modelDetail.trim().isEmpty
        ? 'Try: “add captions”, “remove silence”, “split on beats”, “hashtags”.'
        : modelDetail.trim(),
    fromKeywords: false,
  );
}
