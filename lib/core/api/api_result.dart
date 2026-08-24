// Generic API result types for the core networking layer.
//
// Use [Result] as the return type for service methods so callers can
// exhaustively handle success and failure without try/catch at the UI layer.

/// A sealed result type representing either a successful value or a failure.
///
/// Pattern-match with `switch` / `if (result case Success(:final data))`
/// to handle both outcomes safely.
sealed class Result<T> {
  /// Creates a [Result] base instance.
  const Result();
}

/// Successful outcome of an API (or other) operation.
///
/// Holds the typed [data] returned by the operation.
final class Success<T> extends Result<T> {
  /// Creates a success result containing [data].
  ///
  /// [data] — The value produced by the successful operation.
  const Success(this.data);

  /// The successful payload.
  final T data;
}

/// Failed outcome of an API (or other) operation.
///
/// Holds a user-facing [message] and a stable [code] for programmatic handling.
/// Never carries raw stack traces or internal exception details.
final class Failure<T> extends Result<T> {
  /// Creates a failure result.
  ///
  /// [message] — Human-readable error text safe to show in the UI.
  /// [code] — Machine-readable error identifier (e.g. `"401"`, `"TIMEOUT"`).
  const Failure({
    required this.message,
    required this.code,
  });

  /// User-friendly error message suitable for display.
  final String message;

  /// Stable error code for branching logic (retry, logout, etc.).
  final String code;
}

/// Bridges a [Failure] into throw-based APIs such as Riverpod `AsyncValue`.
///
/// Providers that receive [Result] should throw this on [Failure] so the UI can
/// rebuild with an error state and recover a [Failure] for error widgets.
final class FailureException implements Exception {
  /// Creates an exception from failure [message] and [code].
  ///
  /// [message] — User-facing error text.
  /// [code] — Stable error code from the original [Failure].
  const FailureException({
    required this.message,
    required this.code,
  });

  /// Creates a [FailureException] from an existing [Failure].
  ///
  /// [failure] — Source failure to adapt.
  static FailureException fromFailure<T>(Failure<T> failure) {
    return FailureException(message: failure.message, code: failure.code);
  }

  /// User-facing error message.
  final String message;

  /// Stable error code.
  final String code;

  /// Converts back to a typed [Failure] for UI widgets.
  Failure<T> toFailure<T>() => Failure<T>(message: message, code: code);

  @override
  String toString() => message;
}
