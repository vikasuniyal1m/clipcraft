// Extracted video filmstrip & B-roll timeline tracks with progressive thumbnails.

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/video_clip.dart';
import '../providers/editor_provider.dart';
import '../utils/filmstrip_thumbnail_cache.dart';
import '../utils/timeline_layout.dart';
import 'editor_studio_chrome.dart';

/// Target width of one filmstrip still, in logical pixels.
const double _kThumbTileWidth = 48;

/// Upper bound on stills per clip, so a long clip cannot flood the raster.
const int _kMaxThumbTilesPerClip = 24;

/// Decode width for fallback filmstrip stills, in device pixels.
const int _kThumbDecodeWidth = 128;

/// Main horizontal video filmstrip track for the editor timeline dock.
class EditorFilmstripTrack extends ConsumerWidget {
  const EditorFilmstripTrack({
    super.key,
    required this.projectId,
    required this.clips,
    required this.showMuteBadge,
    this.pixelsPerSecond = kTimelinePixelsPerSecond,
    this.fullClips,
    this.onClipTap,
  });

  final String projectId;
  final List<VideoClip> clips;

  /// Full project clip list — used to map filmstrip index → project index.
  final List<VideoClip>? fullClips;
  final bool showMuteBadge;
  final double pixelsPerSecond;
  final ValueChanged<int>? onClipTap;

  int _projectIndex(int filmIndex) {
    final all = fullClips;
    if (all == null || all.isEmpty) return filmIndex;
    final id = clips[filmIndex].id;
    final found = all.indexWhere((c) => c.id == id);
    return found >= 0 ? found : filmIndex;
  }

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
                  final projectIndex = _projectIndex(index);
                  final isSelected = projectIndex == selected;
                  final width = timelineWidthForMs(
                    clip.visibleDurationMs,
                    pixelsPerSecond: pixelsPerSecond,
                  );
                  final frameCount = math
                      .max(1, (width / _kThumbTileWidth).floor())
                      .clamp(1, _kMaxThumbTilesPerClip);
                  final sampleTimes = computeFilmstripSampleTimesMs(
                    trimStartMs: clip.trimStartMs,
                    trimEndMs: clip.effectiveTrimEndMs,
                    frameCount: frameCount,
                  );
                  return GestureDetector(
                    onTap: () {
                      ref
                          .read(selectedClipIndexProvider(projectId).notifier)
                          .state = projectIndex;
                      ref
                          .read(
                            selectedAudioTrackIdProvider(projectId).notifier,
                          )
                          .state = null;
                      ref
                          .read(
                            selectedOriginalAudioProvider(projectId).notifier,
                          )
                          .state = false;
                      ref.read(audioLanesExpandedProvider.notifier).state =
                          false;
                      onClipTap?.call(projectIndex);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: width,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isSelected
                              ? home.linkTextColor
                              : kEditorStudioDivider,
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          RepaintBoundary(
                            child: Row(
                              children: [
                                for (var f = 0; f < sampleTimes.length; f++)
                                  Expanded(
                                    child: _FilmstripFrameTile(
                                      clip: clip,
                                      sampleTimeMs: sampleTimes[f],
                                    ),
                                  ),
                              ],
                            ),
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
                          for (final marker in clip.markers)
                            if (clip.visibleDurationMs > 0)
                              Positioned(
                                left: (marker.timeMs / clip.visibleDurationMs)
                                        .clamp(0.0, 1.0) *
                                    width -
                                    3,
                                top: 2,
                                child: const Icon(
                                  Icons.flag,
                                  size: 10,
                                  color: Color(0xFFE11D48),
                                ),
                              ),
                          if (clip.hasExportTransition &&
                              index < clips.length - 1)
                            Positioned(
                              right: 2,
                              top: 0,
                              bottom: 0,
                              child: Center(
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: home.linkTextColor,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.35),
                                        blurRadius: 3,
                                      ),
                                    ],
                                  ),
                                  child: const Icon(
                                    Icons.movie_filter_rounded,
                                    size: 11,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          if (clip.reversed)
                            const Positioned(
                              left: 4,
                              bottom: 4,
                              child: Icon(
                                Icons.replay_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          if (clip.chromaKey.isActive)
                            const Positioned(
                              right: 4,
                              bottom: 4,
                              child: Icon(
                                Icons.auto_fix_high_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          if (clip.keyframes.isNotEmpty)
                            const Positioned(
                              right: 4,
                              top: 4,
                              child: Icon(
                                Icons.timeline_rounded,
                                size: 12,
                                color: Color(0xFFFBBF24),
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

/// Free-placed B-roll clips under the main filmstrip.
class EditorBrollLane extends ConsumerWidget {
  const EditorBrollLane({
    super.key,
    required this.projectId,
    required this.clips,
    required this.allClips,
    this.pixelsPerSecond = kTimelinePixelsPerSecond,
    this.onClipTap,
  });

  final String projectId;
  final List<VideoClip> clips;
  final List<VideoClip> allClips;
  final double pixelsPerSecond;
  final ValueChanged<int>? onClipTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = context.editorHomeTheme;
    final selected = ref.watch(selectedClipIndexProvider(projectId));

    return Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned.fill(
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'B-roll',
              style: TextStyle(
                color: kEditorStudioMuted,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        for (final clip in clips)
          Builder(
            builder: (context) {
              final fullIndex = allClips.indexWhere((c) => c.id == clip.id);
              final left = timelineWidthForMs(
                clip.timelineStartMs,
                pixelsPerSecond: pixelsPerSecond,
              );
              final width = timelineWidthForMs(
                clip.visibleDurationMs,
                pixelsPerSecond: pixelsPerSecond,
              ).clamp(24.0, 100000.0);
              final isSelected = fullIndex == selected;
              return Positioned(
                left: left,
                top: 0,
                bottom: 0,
                width: width,
                child: GestureDetector(
                  onTap: () {
                    if (fullIndex < 0) return;
                    ref
                        .read(selectedClipIndexProvider(projectId).notifier)
                        .state = fullIndex;
                    onClipTap?.call(fullIndex);
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFA855F7).withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color:
                            isSelected ? home.linkTextColor : Colors.white24,
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      clip.originalFileName?.trim().isNotEmpty == true
                          ? clip.originalFileName!
                          : 'B-roll',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

/// Progressive filmstrip tile that displays a time-spaced frame from
/// [FilmstripThumbnailCache] once loaded, falling back smoothly to the clip's
/// initial thumbnail file while loading.
class _FilmstripFrameTile extends StatefulWidget {
  const _FilmstripFrameTile({
    required this.clip,
    required this.sampleTimeMs,
  });

  final VideoClip clip;
  final int sampleTimeMs;

  @override
  State<_FilmstripFrameTile> createState() => _FilmstripFrameTileState();
}

class _FilmstripFrameTileState extends State<_FilmstripFrameTile> {
  static final Map<String, bool> _exists = <String, bool>{};

  static bool _fileExists(String path) =>
      _exists.putIfAbsent(path, () => File(path).existsSync());

  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _resolveFrame();
  }

  @override
  void didUpdateWidget(covariant _FilmstripFrameTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clip.sourcePath != widget.clip.sourcePath ||
        oldWidget.sampleTimeMs != widget.sampleTimeMs) {
      _resolveFrame();
    }
  }

  void _resolveFrame() {
    final source = widget.clip.playbackSourcePath;
    if (source.isEmpty || !_fileExists(source)) {
      _bytes = null;
      return;
    }
    final cached = FilmstripThumbnailCache.instance
        .getCached(source, widget.sampleTimeMs);
    if (cached != null) {
      _bytes = cached;
      return;
    }
    _bytes = null;
    final requestedSource = source;
    final requestedTime = widget.sampleTimeMs;
    FilmstripThumbnailCache.instance
        .request(requestedSource, requestedTime)
        .then((bytes) {
      if (!mounted || bytes == null) return;
      if (widget.clip.playbackSourcePath != requestedSource ||
          widget.sampleTimeMs != requestedTime) {
        return;
      }
      setState(() => _bytes = bytes);
    });
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes != null) {
      return Image.memory(
        bytes,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.low,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _fallbackStill(),
      );
    }
    return _fallbackStill();
  }

  Widget _fallbackStill() {
    final path = widget.clip.thumbnailPath;
    if (path != null && _fileExists(path)) {
      return Image.file(
        File(path),
        fit: BoxFit.cover,
        cacheWidth: _kThumbDecodeWidth,
        filterQuality: FilterQuality.low,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) {
          _exists[path] = false;
          return const _ThumbPlaceholder();
        },
      );
    }
    return const _ThumbPlaceholder();
  }
}

class _ThumbPlaceholder extends StatelessWidget {
  const _ThumbPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: kEditorStudioSurface,
      child: Icon(
        Icons.videocam_outlined,
        color: kEditorStudioMuted,
      ),
    );
  }
}
