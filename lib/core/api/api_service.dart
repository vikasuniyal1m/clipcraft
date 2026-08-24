// High-level HTTP API facade built on [DioClient].
//
// Exposes generic GET/POST/PUT/DELETE helpers that always return [Result]
// and never throw to the caller. Dio failures are mapped via error_handler.

import 'package:dio/dio.dart';

import 'api_result.dart';
import 'dio_client.dart';
import 'error_handler.dart';

/// Typed HTTP helper that wraps Dio calls in [Result] outcomes.
///
/// Pass an optional [parser] to map raw response JSON into [T]; otherwise the
/// response body is cast to [T].
class ApiService {
  /// Creates an [ApiService] backed by the given [dioClient].
  ///
  /// [dioClient] — Configured client that supplies the shared [Dio] instance.
  ApiService({required DioClient dioClient}) : _dio = dioClient.dio;

  final Dio _dio;

  /// Performs an HTTP GET request to [path].
  ///
  /// [path] — Endpoint path relative to the configured base URL.
  /// [queryParameters] — Optional query string parameters.
  /// [options] — Optional Dio [Options] (headers, response type, etc.).
  /// [parser] — Optional mapper from raw response data to [T].
  ///
  /// Returns [Success] with parsed data, or [Failure] with a user-facing message.
  Future<Result<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
    T Function(dynamic data)? parser,
  }) {
    return _request<T>(
      () => _dio.get<dynamic>(
        path,
        queryParameters: queryParameters,
        options: options,
      ),
      parser: parser,
    );
  }

  /// Performs an HTTP POST request to [path].
  ///
  /// [path] — Endpoint path relative to the configured base URL.
  /// [data] — Optional request body.
  /// [queryParameters] — Optional query string parameters.
  /// [options] — Optional Dio [Options] (headers, response type, etc.).
  /// [parser] — Optional mapper from raw response data to [T].
  ///
  /// Returns [Success] with parsed data, or [Failure] with a user-facing message.
  Future<Result<T>> post<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    T Function(dynamic data)? parser,
  }) {
    return _request<T>(
      () => _dio.post<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      ),
      parser: parser,
    );
  }

  /// Performs an HTTP PUT request to [path].
  ///
  /// [path] — Endpoint path relative to the configured base URL.
  /// [data] — Optional request body.
  /// [queryParameters] — Optional query string parameters.
  /// [options] — Optional Dio [Options] (headers, response type, etc.).
  /// [parser] — Optional mapper from raw response data to [T].
  ///
  /// Returns [Success] with parsed data, or [Failure] with a user-facing message.
  Future<Result<T>> put<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    T Function(dynamic data)? parser,
  }) {
    return _request<T>(
      () => _dio.put<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      ),
      parser: parser,
    );
  }

  /// Performs an HTTP DELETE request to [path].
  ///
  /// [path] — Endpoint path relative to the configured base URL.
  /// [data] — Optional request body.
  /// [queryParameters] — Optional query string parameters.
  /// [options] — Optional Dio [Options] (headers, response type, etc.).
  /// [parser] — Optional mapper from raw response data to [T].
  ///
  /// Returns [Success] with parsed data, or [Failure] with a user-facing message.
  Future<Result<T>> delete<T>(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
    T Function(dynamic data)? parser,
  }) {
    return _request<T>(
      () => _dio.delete<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
        options: options,
      ),
      parser: parser,
    );
  }

  /// Executes [call], maps the response body to [T], and catches all errors.
  ///
  /// [call] — Dio request future to execute.
  /// [parser] — Optional mapper from raw response data to [T].
  ///
  /// Returns [Success] or [Failure]; never throws to the caller.
  Future<Result<T>> _request<T>(
    Future<Response<dynamic>> Function() call, {
    T Function(dynamic data)? parser,
  }) async {
    try {
      final response = await call();
      final raw = response.data;
      final data = parser != null ? parser(raw) : raw as T;
      return Success<T>(data);
    } on DioException catch (error) {
      return Failure<T>(
        message: mapDioErrorToMessage(error),
        code: mapDioErrorToCode(error),
      );
    } catch (_) {
      return Failure<T>(
        message: 'Something went wrong. Please try again.',
        code: 'UNKNOWN',
      );
    }
  }
}
