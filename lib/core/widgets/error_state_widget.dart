// Error placeholder driven by API [Failure], with a retry action.
//
// Pair with ApiService results: on Failure, show this widget and call
// [onRetry] to re-run the request.

import 'package:flutter/material.dart';

import '../api/api_result.dart';

/// Displays a [Failure] message and a retry button.
///
/// Typical usage after an API call:
/// ```dart
/// switch (result) {
///   case Failure failure:
///     return ErrorStateWidget(failure: failure, onRetry: loadAgain);
///   case Success(:final data):
///     // render data
/// }
/// ```
class ErrorStateWidget<T> extends StatelessWidget {
  /// Creates an error state from a [Failure].
  ///
  /// [failure] — API (or other) failure providing [Failure.message].
  /// [onRetry] — Invoked when the user taps the retry button.
  /// [retryLabel] — Label for the retry button; defaults to `"Retry"`.
  const ErrorStateWidget({
    super.key,
    required this.failure,
    required this.onRetry,
    this.retryLabel = 'Retry',
  });

  /// Failure whose user-facing [Failure.message] is shown.
  final Failure<T> failure;

  /// Callback fired when the user requests another attempt.
  final VoidCallback onRetry;

  /// Text on the retry button.
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.error_outline,
              size: 48,
              color: colorScheme.error,
            ),
            const SizedBox(height: 16),
            Text(
              failure.message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.tonal(
              onPressed: onRetry,
              child: Text(retryLabel),
            ),
          ],
        ),
      ),
    );
  }
}
