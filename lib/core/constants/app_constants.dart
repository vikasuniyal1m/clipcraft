// App-wide UI and branding constants for the starter kit.

/// Shared constants used across theme, layout, and motion.
abstract final class AppConstants {
  /// Display name shown in MaterialApp title and about surfaces.
  static const String appName = 'Flutter Starter Kit';

  /// Default horizontal/vertical page padding.
  static const double defaultPadding = 24;

  /// Compact padding for list tiles and dense layouts.
  static const double compactPadding = 16;

  /// Standard corner radius for buttons, inputs, and sheets.
  static const double defaultRadius = 12;

  /// Short UI animation (e.g. fades, small transitions).
  static const Duration shortAnimation = Duration(milliseconds: 200);

  /// Medium UI animation (e.g. page transitions, sheets).
  static const Duration mediumAnimation = Duration(milliseconds: 300);

  /// Dio / API connect and receive timeout.
  static const Duration apiTimeout = Duration(seconds: 15);

  /// Max image upload size enforced in Storage rules (bytes).
  static const int maxImageUploadBytes = 5 * 1024 * 1024;
}
