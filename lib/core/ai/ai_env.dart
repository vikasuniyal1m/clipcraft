// Reads AI provider settings from `.env`.

import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Shared helpers for STT / LLM / TTS keys loaded via `flutter_dotenv`.
abstract final class AiEnv {
  static String _read(String key, [String fallback = '']) {
    final value = dotenv.env[key]?.trim() ?? '';
    return value.isEmpty ? fallback : value;
  }

  /// True when Groq/Whisper STT is configured.
  static bool get isSttConfigured => _read('STT_API_KEY').isNotEmpty;

  /// True when Gemini (or other) LLM is configured.
  static bool get isLlmConfigured => _read('LLM_API_KEY').isNotEmpty;

  /// True when ElevenLabs (or other) TTS is configured.
  static bool get isTtsConfigured => _read('TTS_API_KEY').isNotEmpty;

  static String get llmProvider => _read('LLM_PROVIDER', 'gemini');

  static String get llmApiKey => _read('LLM_API_KEY');

  /// Model id only (no `models/` prefix). Prefer `-latest` aliases with Genkit.
  static String get llmModel {
    var model = _read('LLM_MODEL', 'gemini-flash-latest');
    if (model.startsWith('models/')) {
      model = model.substring('models/'.length);
    }
    return model;
  }

  static String get llmApiUrl => _read(
        'LLM_API_URL',
        'https://generativelanguage.googleapis.com/v1beta/models',
      );

  static String get ttsProvider => _read('TTS_PROVIDER', 'elevenlabs');

  static String get ttsApiKey => _read('TTS_API_KEY');

  static String get ttsApiUrl =>
      _read('TTS_API_URL', 'https://api.elevenlabs.io/v1');

  static String get ttsVoiceId =>
      _read('TTS_VOICE_ID', 'JBFqnCBsd6RMkjVDRZzb');

  static String get ttsModel =>
      _read('TTS_MODEL', 'eleven_multilingual_v2');
}
