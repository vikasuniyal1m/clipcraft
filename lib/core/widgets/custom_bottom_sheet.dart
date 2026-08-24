// Helper to present a themed modal bottom sheet with arbitrary content.

import 'package:flutter/material.dart';

/// Displays a themed modal bottom sheet containing [child].
///
/// [context] — Build context used to present the sheet.
/// [child] — Content widget placed inside the sheet.
/// [isScrollControlled] — When `true`, the sheet can expand with keyboard /
///   scrollable content (wrap tall content in padding as needed).
/// [showDragHandle] — Whether to show the Material 3 drag handle.
/// [isDismissible] — Whether tapping the barrier dismisses the sheet.
/// [enableDrag] — Whether the sheet can be dragged to dismiss.
///
/// Returns the value passed to [Navigator.pop] from within [child], if any.
Future<T?> showCustomBottomSheet<T>({
  required BuildContext context,
  required Widget child,
  bool isScrollControlled = false,
  bool showDragHandle = true,
  bool isDismissible = true,
  bool enableDrag = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    showDragHandle: showDragHandle,
    isDismissible: isDismissible,
    enableDrag: enableDrag,
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: showDragHandle ? 0 : 16,
            bottom: 16 + MediaQuery.viewInsetsOf(sheetContext).bottom,
          ),
          child: child,
        ),
      );
    },
  );
}
