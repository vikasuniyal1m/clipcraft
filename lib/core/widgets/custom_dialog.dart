// Themed confirmation dialog that pops a [bool] result.
//
// Call [showCustomDialog] and await `true` (confirm) or `false` (cancel).

import 'package:flutter/material.dart';

/// Shows a themed confirmation dialog and returns the user's choice.
///
/// [context] — Build context used to present the dialog.
/// [title] — Dialog title.
/// [message] — Body text explaining the action.
/// [confirmLabel] — Confirm button label; defaults to `"Confirm"`.
/// [cancelLabel] — Cancel button label; defaults to `"Cancel"`.
/// [isDestructive] — When `true`, styles the confirm action with the error color.
///
/// Returns `true` if confirmed, `false` if cancelled, or `null` if dismissed.
Future<bool?> showCustomDialog({
  required BuildContext context,
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool isDestructive = false,
}) {
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => CustomDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      isDestructive: isDestructive,
    ),
  );
}

/// Confirmation dialog UI used by [showCustomDialog].
///
/// Prefer [showCustomDialog] from feature code; use this widget only when you
/// need to embed the dialog content yourself.
class CustomDialog extends StatelessWidget {
  /// Creates a confirmation dialog body.
  ///
  /// [title] — Dialog title.
  /// [message] — Supporting message.
  /// [confirmLabel] — Label for the positive action.
  /// [cancelLabel] — Label for the dismiss action.
  /// [isDestructive] — Styles confirm with [ColorScheme.error] when `true`.
  const CustomDialog({
    super.key,
    required this.title,
    required this.message,
    this.confirmLabel = 'Confirm',
    this.cancelLabel = 'Cancel',
    this.isDestructive = false,
  });

  /// Dialog title text.
  final String title;

  /// Dialog body text.
  final String message;

  /// Confirm button label.
  final String confirmLabel;

  /// Cancel button label.
  final String cancelLabel;

  /// Whether the confirm action is destructive.
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancelLabel),
        ),
        FilledButton(
          style: isDestructive
              ? FilledButton.styleFrom(
                  backgroundColor: colorScheme.error,
                  foregroundColor: colorScheme.onError,
                )
              : null,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    );
  }
}
