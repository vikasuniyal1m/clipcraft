// Reusable AppBar that follows [AppTheme] / [ThemeData.appBarTheme].

import 'package:flutter/material.dart';

/// A themed [AppBar] for feature screens.
///
/// Uses colors and title styles from the current [ThemeData]; avoid hardcoding
/// colors here so light/dark mode stay consistent.
class CustomAppBar extends StatelessWidget implements PreferredSizeWidget {
  /// Creates a themed app bar.
  ///
  /// [title] — Title text shown in the bar.
  /// [actions] — Optional trailing action widgets.
  /// [leading] — Optional leading widget; defaults to the platform back button
  /// when a route can pop.
  /// [centerTitle] — Overrides theme centering when non-null.
  /// [automaticallyImplyLeading] — Whether to auto-add a back button.
  const CustomAppBar({
    super.key,
    required this.title,
    this.actions,
    this.leading,
    this.centerTitle,
    this.automaticallyImplyLeading = true,
  });

  /// App bar title.
  final String title;

  /// Trailing action widgets.
  final List<Widget>? actions;

  /// Optional leading widget.
  final Widget? leading;

  /// When set, overrides [AppBarTheme.centerTitle].
  final bool? centerTitle;

  /// Whether Flutter should imply a leading back button.
  final bool automaticallyImplyLeading;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: Text(title),
      actions: actions,
      leading: leading,
      centerTitle: centerTitle,
      automaticallyImplyLeading: automaticallyImplyLeading,
    );
  }
}
