// Microphone capture contract so Record UI can be tested without a device.

/// Starts / stops / cancels a single recording session.
abstract class IMicRecorder {
  /// Begins capturing audio to [filePath].
  Future<void> start({required String filePath});

  /// Stops capture and returns the file path, or `null` if nothing was written.
  Future<String?> stop();

  /// Aborts capture and discards the in-progress file.
  Future<void> cancel();

  /// Releases native recorder resources.
  Future<void> dispose();
}
