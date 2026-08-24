// Centered themed loading spinner for full-screen or section loading states.

import 'package:flutter/material.dart';

/// A centered [CircularProgressIndicator] using the theme's progress color.
///
/// Use while waiting on an API call before you have Success/Failure data.
class LoadingIndicator extends StatelessWidget {
  /// Creates a centered loading spinner.
  ///
  /// [size] — Diameter of the indicator; defaults to 36.
  /// [strokeWidth] — Stroke thickness; defaults to 3.
  const LoadingIndicator({
    super.key,
    this.size = 36,
    this.strokeWidth = 3,
  });

  /// Width and height of the spinner.
  final double size;

  /// Stroke width of the circular indicator.
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: size,
        height: size,
        child: CircularProgressIndicator(strokeWidth: strokeWidth),
      ),
    );
  }
}
