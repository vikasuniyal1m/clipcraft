// Turns a plain script / topic into timed text + marker beats.

import '../../projects/models/clip_marker.dart';
import '../../projects/models/text_layer.dart';

/// One beat extracted from a script line.
class ScriptBeat {
  const ScriptBeat({
    required this.text,
    required this.startMs,
    required this.durationMs,
  });

  final String text;
  final int startMs;
  final int durationMs;
}

/// Splits [script] into beats paced across [timelineDurationMs].
List<ScriptBeat> scriptBeatsFromText({
  required String script,
  required int timelineDurationMs,
  int minBeatMs = 1800,
  int maxBeatMs = 4500,
}) {
  final cleaned = script
      .replaceAll('\r\n', '\n')
      .split(RegExp(r'[\n.?!]+'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (cleaned.isEmpty) return const [];

  final span = timelineDurationMs <= 0 ? cleaned.length * 3000 : timelineDurationMs;
  final per = (span / cleaned.length).round().clamp(minBeatMs, maxBeatMs);
  final beats = <ScriptBeat>[];
  var cursor = 0;
  for (final line in cleaned) {
    beats.add(
      ScriptBeat(
        text: line,
        startMs: cursor,
        durationMs: per,
      ),
    );
    cursor += per;
  }
  return beats;
}

/// Builds text layers for [beats].
List<TextLayer> textLayersFromScriptBeats(List<ScriptBeat> beats) {
  return [
    for (final beat in beats)
      TextLayer(
        id: TextLayer.newId(),
        text: beat.text,
        timelineStartMs: beat.startMs,
        durationMs: beat.durationMs,
        x: 0,
        y: 0.28,
        fontSize: 26,
        fontFamily: 'Montserrat',
        bold: true,
        alignment: 'center',
        backgroundColor: '#99000000',
        inAnimation: 'fade',
        outAnimation: 'fade',
      ),
  ];
}

/// Chapter markers at each beat start (relative to clip local time).
List<ClipMarker> markersFromScriptBeats(
  List<ScriptBeat> beats, {
  required int clipTimelineStartMs,
}) {
  final stamp = DateTime.now().microsecondsSinceEpoch;
  return [
    for (var i = 0; i < beats.length; i++)
      ClipMarker(
        id: 'm_${stamp}_$i',
        timeMs: (beats[i].startMs - clipTimelineStartMs).clamp(0, 1 << 30),
        label: 'Beat ${i + 1}',
      ),
  ];
}
