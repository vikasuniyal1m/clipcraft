// Whisper-compatible speech-to-text over multipart HTTP.

import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;

import '../../../core/ai/ai_env.dart';
import '../../../core/api/api_result.dart';
import '../models/caption_cue.dart';
import 'i_speech_to_text_repository.dart';

/// Default endpoint — Groq's OpenAI-compatible transcription API.
const String _kDefaultSttUrl =
    'https://api.groq.com/openai/v1/audio/transcriptions';
const String _kDefaultSttModel = 'whisper-large-v3-turbo';

/// Groq's free tier rejects uploads over 25 MB; stay just under it.
///
/// At 16 kHz mono PCM this is roughly 12 minutes of audio per clip, and the
/// project is transcribed one clip at a time anyway.
const int _kMaxUploadBytes = 24 * 1024 * 1024;

/// Total tries per clip, including the first one, before giving up.
const int _kMaxAttempts = 3;

/// Calls a Whisper-style `/audio/transcriptions` endpoint and maps the
/// `verbose_json` segments to [CaptionCue]s.
///
/// Defaults to Groq Whisper. The endpoint is OpenAI-compatible, so any other
/// Whisper host works by pointing `STT_API_URL` elsewhere.
///
/// Configure via `.env` (never hardcode the key):
/// ```
/// STT_API_KEY=gsk_...
/// STT_API_URL=https://api.groq.com/openai/v1/audio/transcriptions
/// STT_MODEL=whisper-large-v3-turbo
/// ```
class SpeechToTextRepository implements ISpeechToTextRepository {
  /// Creates a [SpeechToTextRepository], optionally with an injected [dio].
  SpeechToTextRepository({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                sendTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(seconds: 20),
              ),
            );

  final Dio _dio;

  String get _apiKey => AiEnv.sttApiKey;

  String get _url {
    final value = AiEnv.sttApiUrl;
    return value.isEmpty ? _kDefaultSttUrl : value;
  }

  String get _model {
    final value = AiEnv.sttModel;
    return value.isEmpty ? _kDefaultSttModel : value;
  }

  @override
  bool get isConfigured => _apiKey.isNotEmpty;

  @override
  Future<Result<List<CaptionCue>>> transcribe({
    required String audioPath,
    required int audioDurationMs,
    String? languageCode,
  }) async {
    if (!isConfigured) {
      return const Failure(
        message:
            'Auto Caption needs a speech service key before it can run.',
        code: 'STT_NOT_CONFIGURED',
      );
    }

    final file = File(audioPath);
    if (!file.existsSync()) {
      return const Failure(
        message: 'Could not read the audio for captions.',
        code: 'STT_AUDIO_MISSING',
      );
    }
    if (file.lengthSync() > _kMaxUploadBytes) {
      return const Failure(
        message: 'This clip is too long to caption. Split it and try again.',
        code: 'STT_AUDIO_TOO_LARGE',
      );
    }

    // A multipart body cannot be replayed, so rebuild it for every attempt.
    Future<FormData> buildForm() async {
      return FormData.fromMap({
        'model': _model,
        // verbose_json is required for any timestamps at all; asking for both
        // granularities gives segment metadata plus per-word timings.
        'response_format': 'verbose_json',
        'timestamp_granularities[]': ['segment', 'word'],
        // Captions should be a literal transcript, not a creative rewrite.
        'temperature': '0',
        if (languageCode != null && languageCode.isNotEmpty)
          'language': languageCode,
        'file': await MultipartFile.fromFile(
          audioPath,
          filename: p.basename(audioPath),
        ),
      });
    }

    DioException? lastError;
    for (var attempt = 0; attempt < _kMaxAttempts; attempt++) {
      try {
        final response = await _dio.post<dynamic>(
          _url,
          data: await buildForm(),
          options: Options(
            headers: {'Authorization': 'Bearer $_apiKey'},
            sendTimeout: const Duration(minutes: 3),
            receiveTimeout: const Duration(minutes: 3),
          ),
        );

        // Dio decodes JSON automatically, but a stray content-type header can
        // leave the body as a raw string.
        final raw = response.data;
        final body = raw is Map<String, dynamic>
            ? raw
            : raw is Map
                ? Map<String, dynamic>.from(raw)
                : raw is String && raw.trim().isNotEmpty
                    ? _decodeJsonObject(raw)
                    : null;
        if (body == null) {
          return const Failure(
            message: 'The speech service returned an unreadable response.',
            code: 'STT_EMPTY_RESPONSE',
          );
        }

        return Success(_parseCues(body, audioDurationMs: audioDurationMs));
      } on DioException catch (error) {
        lastError = error;
        if (attempt == _kMaxAttempts - 1 || !_isRetryable(error)) break;
        await Future<void>.delayed(_retryDelay(error, attempt));
      } catch (_) {
        return const Failure(
          message: 'Could not generate captions. Please try again.',
          code: 'STT_FAILED',
        );
      }
    }

    final error = lastError!;
    return Failure(
      message: _messageForDio(error),
      code: '${error.response?.statusCode ?? 'STT_NETWORK'}',
    );
  }

  /// True for errors that a later attempt could plausibly survive.
  ///
  /// Quota exhaustion also arrives as 429 but retrying can never fix it, so it
  /// is deliberately excluded.
  bool _isRetryable(DioException error) {
    final status = error.response?.statusCode;
    if (status == 429) return !_isQuotaExhausted(error);
    if (status != null && status >= 500) return true;
    return error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.connectionError;
  }

  bool _isQuotaExhausted(DioException error) {
    final data = error.response?.data;
    final text = data is Map ? '$data' : '${data ?? ''}';
    final lower = text.toLowerCase();
    return lower.contains('insufficient_quota') ||
        lower.contains('exceeded your current quota') ||
        lower.contains('billing');
  }

  /// Honours a `Retry-After` header when present, else backs off 2s, 4s, 8s.
  Duration _retryDelay(DioException error, int attempt) {
    final header = error.response?.headers.value('retry-after');
    final seconds = int.tryParse(header?.trim() ?? '');
    if (seconds != null && seconds > 0 && seconds <= 60) {
      return Duration(seconds: seconds);
    }
    return Duration(seconds: 2 << attempt);
  }

  List<CaptionCue> _parseCues(
    Map<String, dynamic> body, {
    required int audioDurationMs,
  }) {
    final allWords = _parseWords(body['words']);

    final segments = body['segments'];
    if (segments is List && segments.isNotEmpty) {
      final cues = <CaptionCue>[];
      for (final raw in segments) {
        if (raw is! Map) continue;
        final text = (raw['text'] as String?)?.trim() ?? '';
        if (text.isEmpty) continue;
        final startMs = (((raw['start'] as num?)?.toDouble() ?? 0) * 1000)
            .round();
        final endMs =
            (((raw['end'] as num?)?.toDouble() ?? 0) * 1000).round();
        cues.add(
          CaptionCue(
            startMs: startMs,
            endMs: endMs,
            text: text,
            // Groq reports words in one flat list, so hand each segment the
            // words that fall inside its span.
            words: allWords
                .where((w) => w.startMs < endMs && w.endMs > startMs)
                .toList(),
          ),
        );
      }
      if (cues.isNotEmpty) {
        return normalizeCaptionCues(cues, videoDurationMs: audioDurationMs);
      }
    }

    // No segments, but word timings can still be grouped into readable cues.
    if (allWords.isNotEmpty) {
      return normalizeCaptionCues(
        _groupWordsIntoCues(allWords),
        videoDurationMs: audioDurationMs,
      );
    }

    // Some models only return plain text — spread it across the clip so the
    // user still gets a usable caption they can edit.
    final text = (body['text'] as String?)?.trim() ?? '';
    // An empty transcript is a normal outcome for a silent clip; the caller
    // reports "no speech found" once every source comes back empty.
    if (text.isEmpty) return const [];
    return normalizeCaptionCues(
      _spreadTextOverDuration(text, audioDurationMs),
      videoDurationMs: audioDurationMs,
    );
  }

  Map<String, dynamic>? _decodeJsonObject(String source) {
    try {
      final decoded = jsonDecode(source);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  List<CaptionWord> _parseWords(Object? raw) {
    if (raw is! List) return const [];
    final words = <CaptionWord>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final text = (item['word'] as String?)?.trim() ?? '';
      if (text.isEmpty) continue;
      words.add(
        CaptionWord(
          startMs: (((item['start'] as num?)?.toDouble() ?? 0) * 1000).round(),
          endMs: (((item['end'] as num?)?.toDouble() ?? 0) * 1000).round(),
          text: text,
        ),
      );
    }
    return words;
  }

  /// Chunks a flat word list into caption-sized cues using the real timings.
  List<CaptionCue> _groupWordsIntoCues(List<CaptionWord> words) {
    const wordsPerCue = 7;
    final cues = <CaptionCue>[];
    for (var i = 0; i < words.length; i += wordsPerCue) {
      final end = (i + wordsPerCue).clamp(0, words.length);
      final chunk = words.sublist(i, end);
      cues.add(
        CaptionCue(
          startMs: chunk.first.startMs,
          endMs: chunk.last.endMs,
          text: chunk.map((w) => w.text).join(' '),
          words: chunk,
        ),
      );
    }
    return cues;
  }

  List<CaptionCue> _spreadTextOverDuration(String text, int durationMs) {
    const wordsPerCue = 7;
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty || durationMs <= 0) return const [];

    final chunks = <String>[];
    for (var i = 0; i < words.length; i += wordsPerCue) {
      final end = (i + wordsPerCue).clamp(0, words.length);
      chunks.add(words.sublist(i, end).join(' '));
    }

    final slice = durationMs ~/ chunks.length;
    return [
      for (var i = 0; i < chunks.length; i++)
        CaptionCue(
          startMs: i * slice,
          endMs: i == chunks.length - 1 ? durationMs : (i + 1) * slice,
          text: chunks[i],
        ),
    ];
  }

  String _messageForDio(DioException error) {
    final status = error.response?.statusCode;

    if (status == 401 || status == 403) {
      return 'Speech service rejected the key. Check your STT API key '
          '(Groq keys start with gsk_).';
    }
    if (status == 404) {
      return 'Speech model "$_model" was not found. Check STT_MODEL.';
    }
    if (status == 413) {
      return 'This clip is too long for the speech service. Split it and try '
          'again.';
    }
    if (status == 400 || status == 415 || status == 422) {
      // Groq echoes a reason here; it is short and safe to surface.
      final detail = _serverMessage(error);
      return detail == null
          ? 'The speech service could not read this clip\'s audio.'
          : 'Speech service rejected the audio: $detail';
    }
    if (status == 429) {
      if (_isQuotaExhausted(error)) {
        return 'Your speech account is out of credit or daily quota. Check '
            'the speech service account.';
      }
      return 'Speech service is busy. We retried a few times — wait a minute '
          'and run it again.';
    }
    if (status != null && status >= 500) {
      return 'The speech service is having trouble right now. Try again '
          'shortly.';
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return 'Captioning timed out. Check your connection and try again.';
    }
    if (error.type == DioExceptionType.connectionError) {
      return 'No internet connection. Auto Caption needs to be online.';
    }
    return 'Could not reach the speech service.';
  }

  /// Pulls the human-readable reason out of an OpenAI/Groq error envelope.
  String? _serverMessage(DioException error) {
    final data = error.response?.data;
    if (data is! Map) return null;
    final err = data['error'];
    final message = err is Map ? err['message'] : data['message'];
    if (message is! String) return null;
    final trimmed = message.trim();
    if (trimmed.isEmpty) return null;
    return trimmed.length > 140 ? '${trimmed.substring(0, 140)}…' : trimmed;
  }
}
