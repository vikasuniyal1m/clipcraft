// ElevenLabs text-to-speech → local audio file.

import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../api/api_result.dart';
import 'ai_env.dart';

/// Calls the configured TTS provider and writes an MP3 into app storage.
class TtsRepository {
  /// Creates a [TtsRepository], optionally with an injected [dio].
  TtsRepository({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 15),
                sendTimeout: const Duration(seconds: 20),
                receiveTimeout: const Duration(seconds: 20),
                responseType: ResponseType.bytes,
              ),
            );

  final Dio _dio;

  /// True when [AiEnv.ttsApiKey] is set.
  bool get isConfigured => AiEnv.isTtsConfigured;

  /// Synthesizes [text] and saves MP3 under the project audio sandbox.
  Future<Result<String>> synthesizeToFile({
    required String projectId,
    required String text,
    String? fileStem,
  }) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) {
      return const Failure(
        message: 'Nothing to speak. Add captions or share copy first.',
        code: 'TTS_EMPTY',
      );
    }
    if (!isConfigured) {
      return const Failure(
        message: 'Add TTS_API_KEY in .env (ElevenLabs) to use AI Voice.',
        code: 'TTS_NOT_CONFIGURED',
      );
    }
    if (AiEnv.ttsProvider != 'elevenlabs') {
      return const Failure(
        message: 'Only ElevenLabs TTS is wired right now.',
        code: 'TTS_PROVIDER',
      );
    }

    final base = AiEnv.ttsApiUrl.replaceAll(RegExp(r'/+$'), '');
    final url = '$base/text-to-speech/${AiEnv.ttsVoiceId}';
    try {
      final response = await _dio.post<List<int>>(
        url,
        data: {
          'text': cleaned.length > 4500 ? cleaned.substring(0, 4500) : cleaned,
          'model_id': AiEnv.ttsModel,
        },
        options: Options(
          headers: {
            'xi-api-key': AiEnv.ttsApiKey,
            'accept': 'audio/mpeg',
            'content-type': 'application/json',
          },
          validateStatus: (code) => code != null && code >= 200 && code < 500,
        ),
      );
      if (response.statusCode == 401 || response.statusCode == 403) {
        return const Failure(
          message: 'ElevenLabs key was rejected. Check TTS_API_KEY.',
          code: 'TTS_AUTH',
        );
      }
      if (response.statusCode != null && response.statusCode! >= 400) {
        return Failure(
          message: 'TTS error (${response.statusCode}). Try again.',
          code: 'TTS_HTTP',
        );
      }
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) {
        return const Failure(
          message: 'TTS returned empty audio.',
          code: 'TTS_EMPTY_AUDIO',
        );
      }

      final docs = await getApplicationDocumentsDirectory();
      final dir =
          Directory(p.join(docs.path, 'editor_media', projectId, 'audio'));
      if (!dir.existsSync()) {
        await dir.create(recursive: true);
      }
      final name = '${fileStem ?? 'tts'}_${DateTime.now().millisecondsSinceEpoch}.mp3';
      final path = p.join(dir.path, name);
      await File(path).writeAsBytes(Uint8List.fromList(bytes), flush: true);
      return Success(path);
    } on DioException catch (error) {
      if (error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout) {
        return const Failure(
          message: 'TTS timed out. Check your connection.',
          code: 'TTS_TIMEOUT',
        );
      }
      return const Failure(
        message: 'Could not reach ElevenLabs. Check your connection.',
        code: 'TTS_NETWORK',
      );
    } catch (_) {
      return const Failure(
        message: 'AI Voice failed. Please try again.',
        code: 'TTS_FAILED',
      );
    }
  }
}
