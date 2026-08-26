// Device microphone capture via the `record` plugin.

import 'package:record/record.dart';

import 'i_mic_recorder.dart';

/// [IMicRecorder] backed by [AudioRecorder].
class DeviceMicRecorder implements IMicRecorder {
  /// Creates a recorder. Pass [audioRecorder] in tests.
  DeviceMicRecorder({AudioRecorder? audioRecorder})
      : _audioRecorder = audioRecorder ?? AudioRecorder();

  final AudioRecorder _audioRecorder;

  @override
  Future<void> start({required String filePath}) {
    return _audioRecorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        numChannels: 1,
        sampleRate: 44100,
      ),
      path: filePath,
    );
  }

  @override
  Future<String?> stop() => _audioRecorder.stop();

  @override
  Future<void> cancel() => _audioRecorder.cancel();

  @override
  Future<void> dispose() => _audioRecorder.dispose();
}
