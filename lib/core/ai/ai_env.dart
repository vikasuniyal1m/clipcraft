// Reads AI provider settings from `--dart-define` (preferred for release
// builds so secrets are never bundled in assets) with a dev-only fallback to
// `flutter_dotenv`.

import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Shared helpers for STT / LLM / TTS configuration.
abstract final class AiEnv {
  static const String _defSttApiKey = String.fromEnvironment('STT_API_KEY');
  static const String _defSttApiUrl = String.fromEnvironment('STT_API_URL');
  static const String _defSttModel = String.fromEnvironment('STT_MODEL');
  static const String _defLlmProvider = String.fromEnvironment('LLM_PROVIDER');
  static const String _defLlmApiKey = String.fromEnvironment('LLM_API_KEY');
  static const String _defLlmModel = String.fromEnvironment('LLM_MODEL');
  static const String _defLlmApiUrl = String.fromEnvironment('LLM_API_URL');
  static const String _defTtsProvider = String.fromEnvironment('TTS_PROVIDER');
  static const String _defTtsApiKey = String.fromEnvironment('TTS_API_KEY');
  static const String _defTtsApiUrl = String.fromEnvironment('TTS_API_URL');
  static const String _defTtsVoiceId = String.fromEnvironment('TTS_VOICE_ID');
  static const String _defTtsModel = String.fromEnvironment('TTS_MODEL');
  static const String _defAiProxyUrl = String.fromEnvironment('AI_PROXY_URL');

  static String _read(String key, String dartDefine, [String fallback = '']) {
    final defined = dartDefine.trim();
    if (defined.isNotEmpty) return defined;
    // `dotenv.env` throws until `load*` runs; .env is optional in production.
    final fromEnv = dotenv.isInitialized ? (dotenv.env[key]?.trim() ?? '') : '';
    return fromEnv.isEmpty ? fallback : fromEnv;
  }

  /// Optional secure backend proxy base URL for production AI requests.
  static String get aiProxyUrl => _read('AI_PROXY_URL', _defAiProxyUrl);

  /// True when Groq/Whisper STT is configured (directly or via proxy).
  static bool get isSttConfigured =>
      sttApiKey.isNotEmpty || aiProxyUrl.isNotEmpty;

  /// True when Gemini (or other) LLM is configured (directly or via proxy).
  static bool get isLlmConfigured =>
      llmApiKey.isNotEmpty || aiProxyUrl.isNotEmpty;

  /// True when ElevenLabs (or other) TTS is configured (directly or via proxy).
  static bool get isTtsConfigured =>
      ttsApiKey.isNotEmpty || aiProxyUrl.isNotEmpty;

  static String get sttApiKey => _read('STT_API_KEY', _defSttApiKey);

  static String get sttApiUrl => _read(
        'STT_API_URL',
        _defSttApiUrl,
        'https://api.groq.com/openai/v1/audio/transcriptions',
      );

  static String get sttModel =>
      _read('STT_MODEL', _defSttModel, 'whisper-large-v3-turbo');

  static String get llmProvider =>
      _read('LLM_PROVIDER', _defLlmProvider, 'gemini');

  static String get llmApiKey => _read('LLM_API_KEY', _defLlmApiKey);

  /// Model id only (no `models/` prefix).
  static String get llmModel {
    var model = _read('LLM_MODEL', _defLlmModel, 'gemini-2.5-flash');
    if (model.startsWith('models/')) {
      model = model.substring('models/'.length);
    }
    return model;
  }

  static String get llmApiUrl => _read(
        'LLM_API_URL',
        _defLlmApiUrl,
        'https://generativelanguage.googleapis.com/v1beta/models',
      );

  static String get ttsProvider =>
      _read('TTS_PROVIDER', _defTtsProvider, 'elevenlabs');

  static String get ttsApiKey => _read('TTS_API_KEY', _defTtsApiKey);

  static String get ttsApiUrl => _read(
        'TTS_API_URL',
        _defTtsApiUrl,
        'https://api.elevenlabs.io/v1',
      );

  static String get ttsVoiceId =>
      _read('TTS_VOICE_ID', _defTtsVoiceId, 'JBFqnCBsd6RMkjVDRZzb');

  static String get ttsModel =>
      _read('TTS_MODEL', _defTtsModel, 'eleven_multilingual_v2');
}
