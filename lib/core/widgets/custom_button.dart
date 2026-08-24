// Themed primary action button with optional loading state.
//
// Shows a spinner and disables taps when [CustomButton.isLoading] is true.

import 'package:flutter/material.dart';

/// A filled action button that respects the app [ThemeData].
///
/// When [isLoading] is `true`, the label is replaced by a small spinner and
/// presses are ignored.
class CustomButton extends StatelessWidget {
  /// Creates a themed button.
  ///
  /// [label] — Text shown on the button when not loading.
  /// [onPressed] — Called when tapped; ignored while loading or if `null`.
  /// [isLoading] — When `true`, shows a spinner and disables interaction.
  /// [expanded] — When `true`, the button stretches to full width.
  const CustomButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.isLoading = false,
    this.expanded = true,
  });

  /// Button label displayed when not loading.
  final String label;

  /// Tap callback; ignored when [isLoading] is `true` or when `null`.
  final VoidCallback? onPressed;

  /// Whether to show a loading spinner and block taps.
  final bool isLoading;

  /// Whether the button should expand to the parent's full width.
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final child = isLoading
        ? SizedBox(
            height: 20,
            width: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: colorScheme.onPrimary,
            ),
          )
        : Text(label);

    final button = FilledButton(
      onPressed: isLoading ? null : onPressed,
      child: child,
    );

    if (!expanded) return button;
    return SizedBox(width: double.infinity, child: button);
  }
}
