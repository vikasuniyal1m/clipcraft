// Configured Dio HTTP client for the core networking layer.
//
// Builds a single [Dio] instance with base URL from `.env`, shared timeouts,
// auth-token injection from [LocalStorage], and debug-only request/response
// logging. Feature code should prefer [ApiService] over using this directly.

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import '../constants/app_constants.dart';
import '../utils/local_storage.dart';

/// Creates and owns a pre-configured [Dio] instance for the app.
///
/// Attach auth headers automatically when a token exists in [LocalStorage].
class DioClient {
  static String _resolveBaseUrl() {
    const defined = String.fromEnvironment('BASE_URL');
    if (defined.trim().isNotEmpty) return defined.trim();
    if (!dotenv.isInitialized) return '';
    return dotenv.env['BASE_URL']?.trim() ?? '';
  }

  /// Creates a [DioClient] that reads the auth token from [localStorage].
  ///
  /// [localStorage] — Initialized [LocalStorage] used to look up the auth token.
  /// Reads `BASE_URL` from `--dart-define` or `.env` when initialized.
  DioClient({required this.localStorage})
      : _dio = Dio(
          BaseOptions(
            baseUrl: _resolveBaseUrl(),
        connectTimeout: AppConstants.apiTimeout,
        receiveTimeout: AppConstants.apiTimeout,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
          ),
        ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: _onRequest,
        onResponse: _onResponse,
        onError: _onError,
      ),
    );
  }

  /// Local storage used to read the persisted auth token.
  final LocalStorage localStorage;

  final Dio _dio;

  /// The underlying configured [Dio] instance.
  ///
  /// Prefer going through [ApiService] for typed `Result` handling.
  Dio get dio => _dio;

  /// Attaches a Bearer auth token from local storage when one is present.
  ///
  /// [options] — Outgoing request options to mutate.
  /// [handler] — Dio interceptor handler used to continue the chain.
  void _onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) {
    final token = localStorage.getString(LocalStorage.authTokenKey);
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }

    if (kDebugMode) {
      debugPrint(
        '[Dio] → ${options.method} ${options.baseUrl}${options.path}'
        '${options.queryParameters.isNotEmpty ? '?${options.queryParameters}' : ''}',
      );
    }

    handler.next(options);
  }

  /// Logs successful responses in debug mode only.
  ///
  /// [response] — The HTTP response received from the server.
  /// [handler] — Dio interceptor handler used to continue the chain.
  void _onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    if (kDebugMode) {
      debugPrint(
        '[Dio] ← ${response.statusCode} ${response.requestOptions.method} '
        '${response.requestOptions.path}',
      );
    }
    handler.next(response);
  }

  /// Logs failed responses in debug mode only (without stack traces).
  ///
  /// [error] — The [DioException] produced by the failed request.
  /// [handler] — Dio interceptor handler used to continue the chain.
  void _onError(
    DioException error,
    ErrorInterceptorHandler handler,
  ) {
    if (kDebugMode) {
      debugPrint(
        '[Dio] ✕ ${error.response?.statusCode ?? error.type.name} '
        '${error.requestOptions.method} ${error.requestOptions.path}',
      );
    }
    handler.next(error);
  }
}
