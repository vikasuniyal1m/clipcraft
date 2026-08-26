// FFmpeg helpers for [VideoClip.speed] during segment export.

/// Appends setpts so video plays at [speed]× (2.0 = twice as fast).
String appendVideoSpeedFilter(String filter, double speed) {
  if ((speed - 1.0).abs() < 0.01) return filter;
  return '$filter,setpts=PTS/${speed.toStringAsFixed(4)}';
}

/// Builds an atempo chain (each stage must stay within 0.5…2.0).
String buildAtempoChain(double speed) {
  var remaining = speed <= 0 ? 1.0 : speed;
  final stages = <String>[];
  while (remaining < 0.5 - 0.001) {
    stages.add('atempo=0.5');
    remaining /= 0.5;
  }
  while (remaining > 2.0 + 0.001) {
    stages.add('atempo=2.0');
    remaining /= 2.0;
  }
  if ((remaining - 1.0).abs() > 0.01) {
    stages.add('atempo=${remaining.toStringAsFixed(4)}');
  }
  return stages.isEmpty ? 'anull' : stages.join(',');
}

/// Audio filter for clip speed, or null when normal speed.
String? buildClipSpeedAudioFilter(double speed) {
  if ((speed - 1.0).abs() < 0.01) return null;
  return buildAtempoChain(speed);
}
