// Empty-list placeholder with a themed icon and message.

import 'package:flutter/material.dart';

/// Shows an icon and message when a list or section has no content.
///
/// Use after a successful API response that returned an empty collection.
class EmptyStateWidget extends StatelessWidget {
  /// Creates an empty-state placeholder.
  ///
  /// [message] — Short explanation shown below the icon.
  /// [icon] — IconData to display; defaults to [Icons.inbox_outlined].
  /// [action] — Optional widget below the message (e.g. a CTA button).
  const EmptyStateWidget({
    super.key,
    required this.message,
    this.icon = Icons.inbox_outlined,
    this.action,
  });

  /// User-facing empty-state message.
  final String message;

  /// Icon rendered above the message.
  final IconData icon;

  /// Optional action widget (button, link, etc.).
  final Widget? action;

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
              icon,
              size: 48,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            if (action != null) ...[
              const SizedBox(height: 24),
              action!,
            ],
          ],
        ),
      ),
    );
  }
}
