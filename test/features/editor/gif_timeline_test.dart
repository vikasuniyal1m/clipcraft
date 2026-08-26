import 'package:flutter_starter_kit/features/editor/widgets/playhead_synced_gif.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('frameIndexForDurations loops with the playhead', () {
    const durations = [100, 100, 100];
    expect(GifTimeline.frameIndexForDurations(durations, 0), 0);
    expect(GifTimeline.frameIndexForDurations(durations, 99), 0);
    expect(GifTimeline.frameIndexForDurations(durations, 100), 1);
    expect(GifTimeline.frameIndexForDurations(durations, 250), 2);
    expect(GifTimeline.frameIndexForDurations(durations, 300), 0);
    expect(GifTimeline.frameIndexForDurations(durations, 650), 0);
  });
}
