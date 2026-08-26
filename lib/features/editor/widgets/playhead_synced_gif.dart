// Playhead-synced GIF decoder for sticker preview.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// One decoded GIF frame and its display duration.
class GifFrameData {
  const GifFrameData({required this.image, required this.durationMs});

  final ui.Image image;
  final int durationMs;
}

/// Decoded GIF loop used to map timeline time to a frame.
class GifTimeline {
  const GifTimeline({required this.frames, required this.totalDurationMs});

  final List<GifFrameData> frames;
  final int totalDurationMs;

  int frameIndexAt(int localMs) {
    return frameIndexForDurations(
      frames.map((f) => f.durationMs).toList(),
      localMs,
    );
  }

  /// Maps clip-local time onto a looping GIF using per-frame durations.
  static int frameIndexForDurations(List<int> durationsMs, int localMs) {
    final total = durationsMs.fold<int>(0, (a, b) => a + b);
    if (durationsMs.isEmpty || total <= 0) return 0;
    var t = localMs % total;
    if (t < 0) t = 0;
    for (var i = 0; i < durationsMs.length; i++) {
      t -= durationsMs[i];
      if (t < 0) return i;
    }
    return durationsMs.length - 1;
  }

  static final Map<String, Future<GifTimeline>> _cache = {};

  static Future<GifTimeline> load(String source) {
    return _cache.putIfAbsent(source, () => decode(source));
  }

  static Future<GifTimeline> decode(String source) async {
    final bytes = await _readBytes(source);
    final codec = await ui.instantiateImageCodec(bytes);
    final frames = <GifFrameData>[];
    var total = 0;
    for (var i = 0; i < codec.frameCount; i++) {
      final frame = await codec.getNextFrame();
      final ms = frame.duration.inMilliseconds;
      final durationMs = ms <= 0 ? 80 : ms;
      frames.add(GifFrameData(image: frame.image, durationMs: durationMs));
      total += durationMs;
    }
    if (frames.isEmpty) {
      throw StateError('GIF has no frames');
    }
    return GifTimeline(frames: frames, totalDurationMs: total);
  }

  static Future<Uint8List> _readBytes(String source) async {
    if (source.startsWith('http://') || source.startsWith('https://')) {
      final request = await HttpClient().getUrl(Uri.parse(source));
      final response = await request.close();
      return consolidateHttpClientResponseBytes(response);
    }
    final file = File(source);
    return file.readAsBytes();
  }
}

/// Renders the GIF frame that matches [localTimelineMs].
class PlayheadSyncedGif extends StatefulWidget {
  const PlayheadSyncedGif({
    super.key,
    required this.source,
    required this.localTimelineMs,
    this.size = 60,
  });

  final String source;
  final int localTimelineMs;
  final double size;

  @override
  State<PlayheadSyncedGif> createState() => _PlayheadSyncedGifState();
}

class _PlayheadSyncedGifState extends State<PlayheadSyncedGif> {
  GifTimeline? _timeline;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant PlayheadSyncedGif oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _timeline = null;
      _error = null;
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final decoded = await GifTimeline.load(widget.source);
      if (!mounted) return;
      setState(() => _timeline = decoded);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Icon(Icons.gif_box_rounded, size: widget.size * 0.7);
    }
    final timeline = _timeline;
    if (timeline == null) {
      return SizedBox(
        width: widget.size,
        height: widget.size,
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    final index = timeline.frameIndexAt(widget.localTimelineMs);
    return RawImage(
      image: timeline.frames[index].image,
      width: widget.size,
      height: widget.size,
      fit: BoxFit.contain,
    );
  }
}
