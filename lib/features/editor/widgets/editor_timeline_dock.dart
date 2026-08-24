// InShot-style timeline dock: home filmstrip vs Audio-tool lanes.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/audio_track.dart';
import '../../projects/models/video_clip.dart';
import '../providers/editor_playback_provider.dart';
import '../providers/editor_provider.dart';
import '../utils/timeline_layout.dart';

/// Bottom timeline. Home page = video only; Audio page = music + video.
class EditorTimelineDock extends ConsumerStatefulWidget {
  const EditorTimelineDock({
    super.key,
    required this.projectId,
    required this.clips,
    required this.onAddMedia,
    this.audioTracks = const [],
    this.isAdding = false,
    this.showAudioLanes = false,
  });

  final String projectId;
  final List<VideoClip> clips;
  final List<AudioTrack> audioTracks;
  final VoidCallback onAddMedia;
  final bool isAdding;

  /// When true this is the Audio tool page (music waveform above filmstrip).
  final bool showAudioLanes;

  @override
  ConsumerState<EditorTimelineDock> createState() => _EditorTimelineDockState();
}

class _EditorTimelineDockState extends ConsumerState<EditorTimelineDock> {
  final ScrollController _scroll = ScrollController();
  bool _userScrolling = false;
  bool _programmaticScroll = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  int _visibleMusicMs(AudioTrack track, int videoMs) {
    if (videoMs <= 0) return track.visibleDurationMs;
    final remaining = videoMs - track.timelineStartMs;
    if (remaining <= 0) return 500;
    return math.min(track.visibleDurationMs, remaining);
  }

  int _timelineMsFromScroll() {
    if (!_scroll.hasClients) return 0;
    return (_scroll.offset / kTimelinePixelsPerSecond * 1000).round();
  }

  void _onScroll() {
    if (_programmaticScroll) return;
    // Don't wait for ScrollStart — offset change means finger is moving.
    if (!_userScrolling) {
      _startUserScrub();
    } else {
      _pushScrubFromScroll();
    }
  }

  void _startUserScrub() {
    if (_userScrolling) return;
    _userScrolling = true;
    ref.read(editorPlaybackProvider.notifier).beginScrub();
    _pushScrubFromScroll();
  }

  void _stopUserScrub() {
    if (!_userScrolling) return;
    _pushScrubFromScroll();
    _userScrolling = false;
    unawaited(ref.read(editorPlaybackProvider.notifier).endScrub());
  }

  void _pushScrubFromScroll() {
    final clips = widget.clips;
    if (clips.isEmpty) return;
    final videoMs = clips.fold<int>(0, (sum, c) => sum + c.visibleDurationMs);
    final timelineMs =
        _timelineMsFromScroll().clamp(0, math.max(0, videoMs - 1)).toInt();
    final mapped = clipSourceAtTimelineMs(clips, timelineMs);
    final selected = ref.read(selectedClipIndexProvider(widget.projectId));
    if (mapped.clipIndex != selected) {
      ref.read(selectedClipIndexProvider(widget.projectId).notifier).state =
          mapped.clipIndex;
    }
    ref.read(editorPlaybackProvider.notifier).scrubToSourceMs(mapped.sourceMs);
  }

  void _followPlayback(int playheadMs) {
    if (_userScrolling || !_scroll.hasClients) return;
    final target = (playheadMs / 1000.0) * kTimelinePixelsPerSecond;
    final max = _scroll.position.maxScrollExtent;
    final next = target.clamp(0.0, max);
    if ((next - _scroll.offset).abs() < 0.8) return;
    _programmaticScroll = true;
    _scroll.jumpTo(next);
    _programmaticScroll = false;
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final muted = ref.watch(clipMutedProvider(widget.projectId));
    final playbackPosition = ref.watch(
      editorPlaybackProvider.select((s) => s.position),
    );
    final selected = ref.watch(selectedClipIndexProvider(widget.projectId));
    final clips = widget.clips;
    final audioTracks = widget.audioTracks;
    final videoMs = clips.fold<int>(0, (sum, c) => sum + c.visibleDurationMs);
    final musicEndMs = widget.showAudioLanes
        ? audioTracks.fold<int>(0, (maxMs, track) {
            final end = track.timelineStartMs + track.visibleDurationMs;
            return end > maxMs ? end : maxMs;
          })
        : 0;
    final timelineMs = math.max(videoMs, musicEndMs);
    final trackWidth = timelineWidthForMs(timelineMs > 0 ? timelineMs : 1000);
    final safeIndex = clips.isEmpty ? 0 : selected.clamp(0, clips.length - 1);
    var playheadMs = 0;
    if (clips.isNotEmpty) {
      if (_scroll.hasClients) {
        playheadMs =
            _timelineMsFromScroll().clamp(0, math.max(0, videoMs)).toInt();
      } else {
        final clip = clips[safeIndex];
        playheadMs = (clip.timelineStartMs +
                playbackPosition.inMilliseconds -
                clip.trimStartMs)
            .clamp(0, timelineMs > 0 ? timelineMs : 0)
            .toInt();
      }
    }

    ref.listen<EditorPlaybackState>(editorPlaybackProvider, (_, next) {
      if (_userScrolling || !next.isPlaying) return;
      final clip = widget.clips.isEmpty
          ? null
          : widget.clips[ref
              .read(selectedClipIndexProvider(widget.projectId))
              .clamp(0, widget.clips.length - 1)];
      if (clip == null) return;
      final ms = (clip.timelineStartMs +
              next.position.inMilliseconds -
              clip.trimStartMs)
          .clamp(0, math.max(0, videoMs))
          .toInt();
      _followPlayback(ms);
    });

    final musicLaneCount =
        widget.showAudioLanes ? math.max(0, audioTracks.length) : 0;
    const rulerHeight = 16.0;
    final laneHeight = (musicLaneCount * 36.0) + 56 + rulerHeight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: math.max(72, laneHeight + 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(width: 10),
              _AddMediaButton(
                isLoading: widget.isAdding,
                onTap: widget.onAddMedia,
                color: home.actionPhotoColor,
              ),
              const SizedBox(width: 6),
              _MuteClipButton(
                muted: muted,
                onTap: () {
                  ref.read(clipMutedProvider(widget.projectId).notifier).state =
                      !muted;
                },
                color: home.actionLabelColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: clips.isEmpty &&
                        (!widget.showAudioLanes || audioTracks.isEmpty)
                    ? Center(
                        child: Text(
                          'Tap + to add media',
                          style: TextStyle(
                            color: home.actionLabelColor.withValues(alpha: 0.7),
                            fontSize: 13,
                          ),
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          const playheadX = 10.0;
                          final endPad = math.max(
                            0.0,
                            constraints.maxWidth - playheadX - 2,
                          );
                          return Stack(
                            children: [
                              NotificationListener<ScrollNotification>(
                                onNotification: (notification) {
                                  if (notification.depth != 0) {
                                    return false;
                                  }
                                  if (_programmaticScroll) {
                                    return false;
                                  }
                                  if (notification is UserScrollNotification) {
                                    if (notification.direction ==
                                        ScrollDirection.idle) {
                                      _stopUserScrub();
                                    } else {
                                      _startUserScrub();
                                    }
                                  } else if (notification
                                      is ScrollStartNotification) {
                                    _startUserScrub();
                                  } else if (notification
                                      is ScrollEndNotification) {
                                    _stopUserScrub();
                                  }
                                  return false;
                                },
                                child: SingleChildScrollView(
                                  controller: _scroll,
                                  scrollDirection: Axis.horizontal,
                                  physics: const ClampingScrollPhysics(),
                                  padding: EdgeInsets.only(
                                    left: playheadX,
                                    right: endPad,
                                  ),
                                  child: SizedBox(
                                    width: trackWidth,
                                    height: laneHeight,
                                    child: ClipRect(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                        if (widget.showAudioLanes)
                                          for (final track in audioTracks)
                                            Padding(
                                              padding: EdgeInsets.only(
                                                left: timelineWidthForMs(
                                                  track.timelineStartMs,
                                                ),
                                                bottom: 4,
                                              ),
                                              child: SizedBox(
                                                width: timelineWidthForMs(
                                                  _visibleMusicMs(
                                                    track,
                                                    videoMs,
                                                  ),
                                                ),
                                                height: 32,
                                                child: _AudioLane(
                                                  label: track.displayName,
                                                  color: home.actionVideoColor,
                                                  textColor:
                                                      home.brandTextColor,
                                                  shadowColor:
                                                      home.createCardColor,
                                                ),
                                              ),
                                            ),
                                        SizedBox(
                                          height: 56,
                                          width: trackWidth,
                                          child: ClipRect(
                                            child: _FilmstripTrack(
                                              projectId: widget.projectId,
                                              clips: clips,
                                              showMuteBadge: muted,
                                            ),
                                          ),
                                        ),
                                        _SecondRuler(
                                          width: trackWidth,
                                          totalMs: timelineMs > 0
                                              ? timelineMs
                                              : 1000,
                                          color: home.actionLabelColor,
                                        ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: playheadX,
                                top: 0,
                                bottom: 0,
                                child: IgnorePointer(
                                  child: Container(
                                    width: 2,
                                    color: home.brandTextColor,
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: AnimatedBuilder(
            animation: _scroll,
            builder: (context, _) {
              final ms = !_scroll.hasClients
                  ? playheadMs
                  : _timelineMsFromScroll()
                      .clamp(0, math.max(0, videoMs))
                      .toInt();
              return Row(
                children: [
                  Text(
                    formatPreciseDurationMs(ms),
                    style: TextStyle(
                      color: home.brandTextColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  Text(
                    formatPreciseDurationMs(videoMs),
                    style: TextStyle(
                      color: home.actionLabelColor.withValues(alpha: 0.7),
                      fontSize: 12,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MuteClipButton extends StatelessWidget {
  const _MuteClipButton({
    required this.muted,
    required this.onTap,
    required this.color,
  });

  final bool muted;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      muted
                          ? Icons.volume_off_rounded
                          : Icons.volume_up_rounded,
                      size: 22,
                      color: color,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      muted ? 'Unmute\nClip' : 'Mute\nClip',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: color,
                        fontSize: 9,
                        height: 1.1,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

class _AudioLane extends StatelessWidget {
  const _AudioLane({
    required this.label,
    required this.color,
    required this.textColor,
    required this.shadowColor,
  });

  final String label;
  final Color color;
  final Color textColor;
  final Color shadowColor;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _AudioWaveformPainter(color: color),
              ),
            ),
            Positioned(
              left: 8,
              top: 0,
              bottom: 0,
              right: 8,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    shadows: [
                      Shadow(
                        color: shadowColor.withValues(alpha: 0.8),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SecondRuler extends StatelessWidget {
  const _SecondRuler({
    required this.width,
    required this.totalMs,
    required this.color,
  });

  final double width;
  final int totalMs;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 16,
      width: width,
      child: CustomPaint(
        size: Size(width, 16),
        painter: _SecondRulerPainter(totalMs: totalMs, color: color),
      ),
    );
  }
}

class _SecondRulerPainter extends CustomPainter {
  _SecondRulerPainter({required this.totalMs, required this.color});

  final int totalMs;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    canvas.clipRect(Offset.zero & size);

    final tickPaint = Paint()
      ..color = color.withValues(alpha: 0.4)
      ..strokeWidth = 1;
    final seconds = math.max(1, (totalMs / 1000).ceil());
    final labelStyle = TextStyle(
      color: color.withValues(alpha: 0.75),
      fontSize: 9,
      fontWeight: FontWeight.w600,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    for (var i = 0; i <= seconds; i++) {
      final x = i * kTimelinePixelsPerSecond;
      if (x > size.width) break;
      canvas.drawLine(Offset(x, 0), Offset(x, 3), tickPaint);
      if (i % 2 != 0) continue;

      final painter = TextPainter(
        text: TextSpan(text: formatTimelineTick(i), style: labelStyle),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: kTimelinePixelsPerSecond);
      if (x + painter.width > size.width + 0.5) continue;
      painter.paint(canvas, Offset(x, 4));
    }
  }

  @override
  bool shouldRepaint(covariant _SecondRulerPainter oldDelegate) {
    return oldDelegate.totalMs != totalMs || oldDelegate.color != color;
  }
}

class _AudioWaveformPainter extends CustomPainter {
  _AudioWaveformPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final paint = Paint()
      ..color = color.withValues(alpha: 0.9)
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    final bars = math.max(8, (size.width / 4).floor());
    for (var i = 0; i < bars; i++) {
      final t = i / bars;
      final h = (0.2 + 0.75 * ((i * 37) % 10) / 10) * size.height;
      final x = t * size.width;
      final top = (size.height - h) / 2;
      canvas.drawLine(Offset(x, top), Offset(x, top + h), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _AudioWaveformPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _AddMediaButton extends StatelessWidget {
  const _AddMediaButton({
    required this.onTap,
    required this.color,
    required this.isLoading,
  });

  final VoidCallback onTap;
  final Color color;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isLoading ? null : onTap,
        customBorder: const CircleBorder(),
        child: Ink(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
          ),
          child: Center(
            child: isLoading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.add, color: Colors.white, size: 28),
          ),
        ),
      ),
    );
  }
}

class _FilmstripTrack extends ConsumerWidget {
  const _FilmstripTrack({
    required this.projectId,
    required this.clips,
    required this.showMuteBadge,
  });

  final String projectId;
  final List<VideoClip> clips;
  final bool showMuteBadge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = context.editorHomeTheme;
    final selected = ref.watch(selectedClipIndexProvider(projectId));

    return ClipRect(
      child: OverflowBox(
        alignment: Alignment.centerLeft,
        maxWidth: double.infinity,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var index = 0; index < clips.length; index++)
          Builder(
            builder: (context) {
              final clip = clips[index];
              final isSelected = index == selected;
              final width = timelineWidthForMs(clip.visibleDurationMs);
              final frameCount = math.max(1, (width / 40).floor());
              return GestureDetector(
                onTap: () {
                  ref.read(selectedClipIndexProvider(projectId).notifier).state =
                      index;
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: width,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isSelected
                          ? home.linkTextColor
                          : home.cardShadowColor.withValues(alpha: 0.45),
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    children: [
                      Row(
                        children: [
                          for (var f = 0; f < frameCount; f++)
                            Expanded(child: _Thumb(clip: clip)),
                        ],
                      ),
                      if (showMuteBadge && index == 0)
                        const Positioned(
                          left: 4,
                          top: 4,
                          child: Icon(
                            Icons.volume_off_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          ],
        ),
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.clip});

  final VideoClip clip;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final path = clip.thumbnailPath;
    if (path != null && File(path).existsSync()) {
      return Image.file(File(path), fit: BoxFit.cover);
    }
    return ColoredBox(
      color: home.createCardColor,
      child: Icon(
        Icons.videocam_outlined,
        color: home.actionLabelColor.withValues(alpha: 0.45),
      ),
    );
  }
}
