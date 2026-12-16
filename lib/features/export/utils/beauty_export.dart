// Soft beauty / skin-smooth proxy for video export.

/// Mild blur + soft lift for [amount] 0…1. Null when off.
String? ffmpegBeautyFilter(double amount) {
  final a = amount.clamp(0.0, 1.0);
  if (a < 0.04) return null;
  final sigma = (0.35 + 1.4 * a).toStringAsFixed(2);
  final bright = (0.04 * a).toStringAsFixed(3);
  final sat = (1 - 0.08 * a).toStringAsFixed(3);
  return 'gblur=sigma=$sigma,eq=brightness=$bright:saturation=$sat:contrast=0.98';
}
