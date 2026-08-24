// Maps low-level Dio exceptions to clean, user-facing error messages.
//
// Keeps networking error presentation consistent across the app and ensures
// raw exception details / stack traces are never exposed to callers or the UI.

import 'package:dio/dio.dart';

/// Converts a [DioException] into a short, user-friendly error string.
///
/// Covers common cases: timeouts, connectivity loss, and typical HTTP status
/// codes (401, 404, 500). Unknown errors fall back to a generic message.
///
/// [error] — The [DioException] thrown by Dio during a request.
///
/// Returns a non-technical string safe to display to end users.
String mapDioErrorToMessage(DioException error) {
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return 'The request timed out. Please try again.';

    case DioExceptionType.connectionError:
      return 'No internet connection. Please check your network and try again.';

    case DioExceptionType.badResponse:
      return _messageForStatusCode(error.response?.statusCode);

    case DioExceptionType.cancel:
      return 'The request was cancelled.';

    case DioExceptionType.badCertificate:
      return 'Secure connection could not be established. Please try again later.';

    case DioExceptionType.unknown:
      return 'Something went wrong. Please try again.';
  }
}

/// Returns a user-facing message for a known HTTP [statusCode].
///
/// [statusCode] — The HTTP status from the response, or `null` if unavailable.
String _messageForStatusCode(int? statusCode) {
  switch (statusCode) {
    case 401:
      return 'Your session has expired. Please sign in again.';
    case 404:
      return 'The requested resource was not found.';
    case 500:
      return 'A server error occurred. Please try again later.';
    default:
      return 'Something went wrong. Please try again.';
  }
}

/// Derives a stable, machine-readable error code from a [DioException].
///
/// Useful alongside [mapDioErrorToMessage] when building a failure result.
///
/// [error] — The [DioException] thrown by Dio during a request.
///
/// Returns codes such as `"TIMEOUT"`, `"NO_INTERNET"`, `"401"`, or `"UNKNOWN"`.
String mapDioErrorToCode(DioException error) {
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return 'TIMEOUT';

    case DioExceptionType.connectionError:
      return 'NO_INTERNET';

    case DioExceptionType.badResponse:
      return (error.response?.statusCode ?? 0).toString();

    case DioExceptionType.cancel:
      return 'CANCELLED';

    case DioExceptionType.badCertificate:
      return 'BAD_CERTIFICATE';

    case DioExceptionType.unknown:
      return 'UNKNOWN';
  }
}
