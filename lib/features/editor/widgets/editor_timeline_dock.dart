// InShot-style timeline dock: home filmstrip vs Audio-tool lanes.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/audio_track.dart';
import '../../projects/models/overlay_stack.dart';
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../../projects/models/video_clip.dart';
import '../providers/editor_action_provider.dart';
import '../providers/editor_playback_provider.dart';
import '../providers/editor_provider.dart';
import '../providers/waveform_provider.dart';
import '../utils/timeline_layout.dart';
import '../utils/waveform_peaks.dart';

/// Bottom timeline. Video filmstrip with an optional audio lane below it.
class EditorTimelineDock extends ConsumerStatefulWidget {
  const EditorTimelineDock({
    super.key,
    required this.projectId,
    required this.clips,
    required this.onAddMedia,
    this.audioTracks = const [],
    this.textLayers = const [],
    this.stickerLayers = const [],
    this.isAdding = false,
    this.showAudioLanes = false,
    this.audioTrimMode = false,
    this.textTrimMode = false,
    this.stickerTrimMode = true,
    this.onSelectOriginalAudio,
    this.onVideoClipTap,
  });

  final String projectId;
  final List<VideoClip> clips;
  final List<AudioTrack> audioTracks;
  final List<TextLayer> textLayers;
  final List<StickerLayer> stickerLayers;
  final VoidCallback onAddMedia;
  final bool isAdding;

  /// When true, render music clips on a lane below the video filmstrip.
  final bool showAudioLanes;

  /// When true, selected audio clips show trim handles instead of move-drag.
  final bool audioTrimMode;

  /// When true, selected text clips show trim handles instead of move-drag.
  final bool textTrimMode;

  /// When true, selected sticker clips show trim handles instead of move-drag.
  final bool stickerTrimMode;

  /// Called when the original video soundtrack clip is tapped.
  final VoidCallback? onSelectOriginalAudio;

  /// Called when a video filmstrip clip is tapped (opens clip actions).
  final ValueChanged<int>? onVideoClipTap;

  @override
  ConsumerState<EditorTimelineDock> createState() => _EditorTimelineDockState();
}

class _EditorTimelineDockState extends ConsumerState<EditorTimelineDock> {
  final ScrollController _scroll = ScrollController();
  bool _userScrolling = false;
  bool _programmaticScroll = false;
  bool _draggingAudio = false;
  String? _draggingAudioTrackId;
  int _dragOriginStartMs = 0;
  double _dragAccumulatedDx = 0;
  final Map<String, int> _audioStartOverrides = {};
  final Map<String, ({int trimStartMs, int trimEndMs, int timelineStartMs})>
      _audioTrimOverrides = {};
  
  // Text layer interaction state
  String? _draggingTextLayerId;
  int _textDragOriginStartMs = 0;
  double _textDragAccumulatedDx = 0;
  final Map<String, int> _textStartOverrides = {};
  final Map<String, ({int trimStartMs, int trimEndMs, int timelineStartMs})>
      _textTrimOverrides = {};

  // Sticker layer interaction state
  String? _draggingStickerLayerId;
  int _stickerDragOriginStartMs = 0;
  double _stickerDragAccumulatedDx = 0;
  final Map<String, int> _stickerStartOverrides = {};
  final Map<String, ({int trimStartMs, int trimEndMs, int timelineStartMs, int durationMs})>
      _stickerTrimOverrides = {};

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant EditorTimelineDock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_audioStartOverrides.isEmpty) return;
    final incoming = {
      for (final track in widget.audioTracks) track.id: track.timelineStartMs,
    };
    final staleIds = <String>[];
    for (final entry in _audioStartOverrides.entries) {
      final persisted = incoming[entry.key];
      if (persisted == null || persisted == entry.value) {
        staleIds.add(entry.key);
      }
    }
    for (final id in staleIds) {
      _audioStartOverrides.remove(id);
    }
    
    // Clean up text layer overrides
    if (_textStartOverrides.isEmpty) return;
    final textIncoming = {
      for (final layer in widget.textLayers) layer.id: layer.timelineStartMs,
    };
    final staleTextIds = <String>[];
    for (final entry in _textStartOverrides.entries) {
      final persisted = textIncoming[entry.key];
      if (persisted == null || persisted == entry.value) {
        staleTextIds.add(entry.key);
      }
    }
    for (final id in staleTextIds) {
      _textStartOverrides.remove(id);
    }

    // Clean up sticker layer overrides
    if (_stickerStartOverrides.isEmpty) return;
    final stickerIncoming = {
      for (final layer in widget.stickerLayers) layer.id: layer.timelineStartMs,
    };
    final staleStickerIds = <String>[];
    for (final entry in _stickerStartOverrides.entries) {
      final persisted = stickerIncoming[entry.key];
      if (persisted == null || persisted == entry.value) {
        staleStickerIds.add(entry.key);
      }
    }
    for (final id in staleStickerIds) {
      _stickerStartOverrides.remove(id);
    }
    if (_stickerTrimOverrides.isNotEmpty) {
      final incomingIds = stickerIncoming.keys.toSet();
      _stickerTrimOverrides.removeWhere((id, _) => !incomingIds.contains(id));
    }
  }

  @override
  void dispose() {
    if (_userScrolling) {
      _userScrolling = false;
      try {
        unawaited(ref.read(editorPlaybackProvider.notifier).endScrub());
      } catch (_) {
        try {
          ref.read(editorPlaybackProvider.notifier).forceClearScrub();
        } catch (_) {}
      }
    }
    _scroll.removeListener(_onScroll);
    _scroll.dispose();
    super.dispose();
  }

  int _effectiveAudioStartMs(AudioTrack track) {
    return _audioStartOverrides[track.id] ?? track.timelineStartMs;
  }

  int _timelineMsFromScroll() {
    if (!_scroll.hasClients) return 0;
    return (_scroll.offset / kTimelinePixelsPerSecond * 1000).round();
  }

  void _onScroll() {
    if (_programmaticScroll || _draggingAudio || _draggingTextLayerId != null || _draggingStickerLayerId != null) return;
    // Don't wait for ScrollStart — offset change means finger is moving.
    if (!_userScrolling) {
      _startUserScrub();
    } else {
      _pushScrubFromScroll();
    }
  }

  void _startUserScrub() {
    if (_userScrolling || _draggingAudio || _draggingTextLayerId != null || _draggingStickerLayerId != null) return;
    _userScrolling = true;
    ref.read(editorPlaybackProvider.notifier).beginScrub();
    _pushScrubFromScroll();
  }

  void _selectAudio(String trackId) {
    ref.read(selectedOriginalAudioProvider(widget.projectId).notifier).state =
        false;
    ref.read(selectedTextLayerIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(selectedStickerLayerIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
        trackId;
    ref.read(audioLanesExpandedProvider.notifier).state = true;
  }

  void _selectOriginalAudio() {
    ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(selectedTextLayerIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(selectedStickerLayerIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(selectedOriginalAudioProvider(widget.projectId).notifier).state =
        true;
    ref.read(audioLanesExpandedProvider.notifier).state = true;
    widget.onSelectOriginalAudio?.call();
  }

  void _selectText(String layerId) {
    ref.read(selectedOriginalAudioProvider(widget.projectId).notifier).state =
        false;
    ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(selectedStickerLayerIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(selectedTextLayerIdProvider(widget.projectId).notifier).state =
        layerId;
    ref.read(audioLanesExpandedProvider.notifier).state = false;
  }

  void _selectSticker(String layerId) {
    ref.read(selectedOriginalAudioProvider(widget.projectId).notifier).state =
        false;
    ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(selectedTextLayerIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(selectedStickerLayerIdProvider(widget.projectId).notifier).state =
        layerId;
    ref.read(audioLanesExpandedProvider.notifier).state = false;
  }

  int _effectiveTextStartMs(TextLayer layer) {
    return _textStartOverrides[layer.id] ?? layer.timelineStartMs;
  }

  int _projectDurationMs() {
    return widget.clips.fold<int>(0, (sum, c) => sum + c.visibleDurationMs);
  }

  void _publishLiveSticker(StickerLayer layer) {
    ref.read(liveStickerTimelineLayerProvider.notifier).state = layer;
  }

  void _clearLiveSticker(String layerId) {
    final live = ref.read(liveStickerTimelineLayerProvider);
    if (live?.id == layerId) {
      ref.read(liveStickerTimelineLayerProvider.notifier).state = null;
    }
  }

  int _effectiveStickerStartMs(StickerLayer layer) {
    return _stickerStartOverrides[layer.id] ?? layer.timelineStartMs;
  }

  AudioTrack _displayTrack(AudioTrack track) {
    final trim = _audioTrimOverrides[track.id];
    if (trim != null) {
      return track.copyWith(
        trimStartMs: trim.trimStartMs,
        trimEndMs: trim.trimEndMs,
        timelineStartMs: trim.timelineStartMs,
      );
    }
    return track.copyWith(timelineStartMs: _effectiveAudioStartMs(track));
  }

  Widget _placedAudioClip({
    required AudioTrack track,
    required EditorHomeTheme home,
    required bool isSelected,
    bool highlighted = false,
  }) {
    final display = _displayTrack(track);
    final geometry = audioTimelineGeometry(
      timelineStartMs: display.timelineStartMs,
      visibleDurationMs: audioTimelineSpanMs(
        display,
        videoEndMs: widget.clips.fold<int>(
          0,
          (sum, c) => sum + c.visibleDurationMs,
        ),
      ),
    );
    final trimMode = widget.audioTrimMode && isSelected;
    return Positioned(
      left: geometry.leftPx,
      top: 4,
      width: geometry.widthPx,
      height: 32,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _selectAudio(track.id),
              onHorizontalDragStart:
                  trimMode ? null : (_) => _onAudioDragStart(track),
              onHorizontalDragUpdate: trimMode
                  ? null
                  : (details) => _onAudioDragUpdate(track, details.delta.dx),
              onHorizontalDragEnd:
                  trimMode ? null : (_) => _onAudioDragEnd(track),
              onHorizontalDragCancel:
                  trimMode ? null : () => _onAudioDragCancel(track),
              child: _AudioLane(
                label:
                    '${display.displayName}  ${formatPreciseDurationMs(display.visibleDurationMs)}',
                color: highlighted ? home.linkTextColor : home.actionVideoColor,
                textColor: home.brandTextColor,
                shadowColor: home.createCardColor,
                accentColor: home.linkTextColor,
                isSelected: isSelected,
                sliceKey: WaveformSliceKey(
                  path: display.sourcePath,
                  trimStartMs: display.trimStartMs,
                  trimEndMs: display.effectiveTrimEndMs,
                ),
              ),
            ),
          ),
          if (trimMode) ...[
            _AudioTrimHandle(
              left: true,
              color: home.linkTextColor,
              onDragStart: () => _onTrimHandleStart(track),
              onDragUpdate: (dx) =>
                  _onTrimHandleUpdate(track, start: true, dx: dx),
              onDragEnd: () => _onTrimHandleEnd(track),
              onDragCancel: () => _onTrimHandleCancel(track),
            ),
            _AudioTrimHandle(
              left: false,
              color: home.linkTextColor,
              onDragStart: () => _onTrimHandleStart(track),
              onDragUpdate: (dx) =>
                  _onTrimHandleUpdate(track, start: false, dx: dx),
              onDragEnd: () => _onTrimHandleEnd(track),
              onDragCancel: () => _onTrimHandleCancel(track),
            ),
          ],
        ],
      ),
    );
  }

  ({int trimStartMs, int trimEndMs, int timelineStartMs}) _trimState(
    AudioTrack track,
  ) {
    return _audioTrimOverrides[track.id] ??
        (
          trimStartMs: track.trimStartMs,
          trimEndMs: track.effectiveTrimEndMs,
          timelineStartMs: _effectiveAudioStartMs(track),
        );
  }

  void _onTrimHandleStart(AudioTrack track) {
    _selectAudio(track.id);
    _draggingAudio = true;
    _draggingAudioTrackId = track.id;
    setState(() {
      _audioTrimOverrides[track.id] = _trimState(track);
    });
  }

  void _onTrimHandleUpdate(AudioTrack track, {required bool start, required double dx}) {
    if (_draggingAudioTrackId != track.id) return;
    final current = _trimState(track);
    final deltaMs = timelineMsForPixelDelta(dx);
    final next = start
        ? audioTrimByStartHandle(
            track: track,
            trimStartMs: current.trimStartMs,
            trimEndMs: current.trimEndMs,
            timelineStartMs: current.timelineStartMs,
            deltaTimelineMs: deltaMs,
          )
        : audioTrimByEndHandle(
            track: track,
            trimStartMs: current.trimStartMs,
            trimEndMs: current.trimEndMs,
            timelineStartMs: current.timelineStartMs,
            deltaTimelineMs: deltaMs,
          );
    setState(() {
      _audioTrimOverrides[track.id] = next;
    });
  }

  void _onTrimHandleEnd(AudioTrack track) {
    if (_draggingAudioTrackId != track.id) return;
    final current = _trimState(track);
    _draggingAudio = false;
    _draggingAudioTrackId = null;
    unawaited(_persistAudioTrim(track.id, current));
  }

  void _onTrimHandleCancel(AudioTrack track) {
    if (_draggingAudioTrackId != track.id) return;
    _draggingAudio = false;
    _draggingAudioTrackId = null;
    setState(() {
      _audioTrimOverrides.remove(track.id);
    });
  }

  Future<void> _persistAudioTrim(
    String trackId,
    ({int trimStartMs, int trimEndMs, int timelineStartMs}) trim,
  ) async {
    final ok = await ref.read(editorActionProvider.notifier).applyAudioTrim(
          projectId: widget.projectId,
          trackId: trackId,
          trimStartMs: trim.trimStartMs,
          trimEndMs: trim.trimEndMs,
          timelineStartMs: trim.timelineStartMs,
        );
    if (!mounted) return;
    setState(() {
      _audioTrimOverrides.remove(trackId);
    });
    if (!ok) {
      // Override cleared so the lane snaps back to the last saved trim.
    }
  }

  void _onAudioDragStart(AudioTrack track) {
    _selectAudio(track.id);
    _draggingAudio = true;
    _draggingAudioTrackId = track.id;
    _dragOriginStartMs = _effectiveAudioStartMs(track);
    _dragAccumulatedDx = 0;
    setState(() {
      _audioStartOverrides[track.id] = _dragOriginStartMs;
    });
  }

  void _onAudioDragUpdate(AudioTrack track, double dx) {
    if (_draggingAudioTrackId != track.id) return;
    _dragAccumulatedDx += dx;
    final preview = clampAudioTimelineStartMs(
      _dragOriginStartMs + timelineMsForPixelDelta(_dragAccumulatedDx),
    );
    setState(() {
      _audioStartOverrides[track.id] = preview;
    });
  }

  void _onAudioDragEnd(AudioTrack track) {
    if (_draggingAudioTrackId != track.id) return;
    final preview =
        _audioStartOverrides[track.id] ?? _effectiveAudioStartMs(track);
    _draggingAudio = false;
    _draggingAudioTrackId = null;
    unawaited(_persistAudioStart(track.id, preview));
  }

  void _onAudioDragCancel(AudioTrack track) {
    if (_draggingAudioTrackId != track.id) return;
    _draggingAudio = false;
    _draggingAudioTrackId = null;
    setState(() {
      _audioStartOverrides.remove(track.id);
    });
  }

  Future<void> _persistAudioStart(String trackId, int startMs) async {
    final ok = await ref.read(editorActionProvider.notifier).moveAudioTrack(
          projectId: widget.projectId,
          trackId: trackId,
          timelineStartMs: startMs,
        );
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _audioStartOverrides.remove(trackId);
      });
    }
  }

  // Text layer interaction methods
  TextLayer _displayLayer(TextLayer layer) {
    final trim = _textTrimOverrides[layer.id];
    if (trim != null) {
      return layer.copyWith(
        trimStartMs: trim.trimStartMs,
        trimEndMs: trim.trimEndMs,
        timelineStartMs: trim.timelineStartMs,
      );
    }
    return layer.copyWith(timelineStartMs: _effectiveTextStartMs(layer));
  }

  // Sticker layer interaction methods
  StickerLayer _displayStickerLayer(StickerLayer layer) {
    final trim = _stickerTrimOverrides[layer.id];
    if (trim != null) {
      return layer.copyWith(
        trimStartMs: trim.trimStartMs,
        trimEndMs: trim.trimEndMs,
        timelineStartMs: trim.timelineStartMs,
        durationMs: trim.durationMs,
      );
    }
    return layer.copyWith(timelineStartMs: _effectiveStickerStartMs(layer));
  }

  ({int trimStartMs, int trimEndMs, int timelineStartMs, int durationMs})
      _stickerTrimState(StickerLayer layer) {
    return _stickerTrimOverrides[layer.id] ??
        (
          trimStartMs: layer.trimStartMs,
          trimEndMs: layer.effectiveTrimEndMs,
          timelineStartMs: _effectiveStickerStartMs(layer),
          durationMs: layer.durationMs,
        );
  }

  ({int trimStartMs, int trimEndMs, int timelineStartMs}) _textTrimState(
    TextLayer layer,
  ) {
    return _textTrimOverrides[layer.id] ??
        (
          trimStartMs: layer.trimStartMs,
          trimEndMs: layer.effectiveTrimEndMs,
          timelineStartMs: _effectiveTextStartMs(layer),
        );
  }

  void _onTextDragStart(TextLayer layer) {
    _selectText(layer.id);
    _draggingTextLayerId = layer.id;
    _textDragOriginStartMs = _effectiveTextStartMs(layer);
    _textDragAccumulatedDx = 0;
    setState(() {
      _textStartOverrides[layer.id] = _textDragOriginStartMs;
    });
  }

  void _onTextDragUpdate(TextLayer layer, double dx) {
    if (_draggingTextLayerId != layer.id) return;
    _textDragAccumulatedDx += dx;
    final preview = clampTextTimelineStartMs(
      _textDragOriginStartMs + timelineMsForPixelDelta(_textDragAccumulatedDx),
    );
    setState(() {
      _textStartOverrides[layer.id] = preview;
    });
  }

  void _onTextDragEnd(TextLayer layer) {
    if (_draggingTextLayerId != layer.id) return;
    final preview =
        _textStartOverrides[layer.id] ?? _effectiveTextStartMs(layer);
    _draggingTextLayerId = null;
    unawaited(_persistTextStart(layer.id, preview));
  }

  void _onTextDragCancel(TextLayer layer) {
    if (_draggingTextLayerId != layer.id) return;
    _draggingTextLayerId = null;
    setState(() {
      _textStartOverrides.remove(layer.id);
    });
  }

  Future<void> _persistTextStart(String layerId, int startMs) async {
    final ok = await ref.read(editorActionProvider.notifier).moveTextLayer(
          projectId: widget.projectId,
          layerId: layerId,
          timelineStartMs: startMs,
        );
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _textStartOverrides.remove(layerId);
      });
    }
  }

  void _onTextTrimHandleStart(TextLayer layer) {
    _selectText(layer.id);
    _draggingTextLayerId = layer.id;
    setState(() {
      _textTrimOverrides[layer.id] = _textTrimState(layer);
    });
  }

  void _onTextTrimHandleUpdate(TextLayer layer, {required bool start, required double dx}) {
    if (_draggingTextLayerId != layer.id) return;
    final current = _textTrimState(layer);
    final deltaMs = timelineMsForPixelDelta(dx);
    final next = start
        ? textTrimByStartHandle(
            layer: layer,
            trimStartMs: current.trimStartMs,
            trimEndMs: current.trimEndMs,
            timelineStartMs: current.timelineStartMs,
            deltaTimelineMs: deltaMs,
          )
        : textTrimByEndHandle(
            layer: layer,
            trimStartMs: current.trimStartMs,
            trimEndMs: current.trimEndMs,
            timelineStartMs: current.timelineStartMs,
            deltaTimelineMs: deltaMs,
          );
    setState(() {
      _textTrimOverrides[layer.id] = next;
    });
  }

  void _onTextTrimHandleEnd(TextLayer layer) {
    if (_draggingTextLayerId != layer.id) return;
    final current = _textTrimState(layer);
    _draggingTextLayerId = null;
    unawaited(_persistTextTrim(layer.id, current));
  }

  void _onTextTrimHandleCancel(TextLayer layer) {
    if (_draggingTextLayerId != layer.id) return;
    _draggingTextLayerId = null;
    setState(() {
      _textTrimOverrides.remove(layer.id);
    });
  }

  Future<void> _persistTextTrim(
    String layerId,
    ({int trimStartMs, int trimEndMs, int timelineStartMs}) trim,
  ) async {
    final ok = await ref.read(editorActionProvider.notifier).applyTextTrim(
          projectId: widget.projectId,
          layerId: layerId,
          trimStartMs: trim.trimStartMs,
          trimEndMs: trim.trimEndMs,
        );
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _textTrimOverrides.remove(layerId);
      });
    }
  }

  void _onStickerDragStart(StickerLayer layer) {
    _selectSticker(layer.id);
    _draggingStickerLayerId = layer.id;
    _stickerDragOriginStartMs = _effectiveStickerStartMs(layer);
    _stickerDragAccumulatedDx = 0;
    setState(() {
      _stickerStartOverrides[layer.id] = _stickerDragOriginStartMs;
    });
    _publishLiveSticker(_displayStickerLayer(layer));
  }

  void _onStickerDragUpdate(StickerLayer layer, double dx) {
    if (_draggingStickerLayerId != layer.id) return;
    _stickerDragAccumulatedDx += dx;
    final visible = _displayStickerLayer(layer).visibleDurationMs;
    final projectMs = _projectDurationMs();
    final maxStart = projectMs > 0 ? projectMs - visible : null;
    final preview = clampStickerTimelineStartMs(
      _stickerDragOriginStartMs + timelineMsForPixelDelta(_stickerDragAccumulatedDx),
      maxStartMs: maxStart,
    );
    setState(() {
      _stickerStartOverrides[layer.id] = preview;
    });
    _publishLiveSticker(_displayStickerLayer(layer));
  }

  void _onStickerDragEnd(StickerLayer layer) {
    if (_draggingStickerLayerId != layer.id) return;
    _draggingStickerLayerId = null;
    final startMs = _stickerStartOverrides[layer.id] ?? _stickerDragOriginStartMs;
    unawaited(_persistStickerStart(layer.id, startMs));
  }

  void _onStickerDragCancel(StickerLayer layer) {
    if (_draggingStickerLayerId != layer.id) return;
    _draggingStickerLayerId = null;
    setState(() {
      _stickerStartOverrides.remove(layer.id);
    });
    _clearLiveSticker(layer.id);
  }

  Future<void> _persistStickerStart(String layerId, int startMs) async {
    final ok = await ref.read(editorActionProvider.notifier).moveStickerLayer(
          projectId: widget.projectId,
          layerId: layerId,
          timelineStartMs: startMs,
        );
    if (!mounted) return;
    _clearLiveSticker(layerId);
    if (!ok) {
      setState(() {
        _stickerStartOverrides.remove(layerId);
      });
    }
  }

  void _onStickerTrimHandleStart(StickerLayer layer) {
    _selectSticker(layer.id);
    _draggingStickerLayerId = layer.id;
    setState(() {
      _stickerTrimOverrides[layer.id] = _stickerTrimState(layer);
    });
    _publishLiveSticker(_displayStickerLayer(layer));
  }

  void _onStickerTrimHandleUpdate(
    StickerLayer layer, {
    required bool start,
    required double dx,
  }) {
    if (_draggingStickerLayerId != layer.id) return;
    final current = _stickerTrimState(layer);
    final deltaMs = timelineMsForPixelDelta(dx);
    final projectMs = _projectDurationMs();
    final next = start
        ? stickerTrimByStartHandle(
            layer: layer,
            trimStartMs: current.trimStartMs,
            trimEndMs: current.trimEndMs,
            timelineStartMs: current.timelineStartMs,
            deltaTimelineMs: deltaMs,
            projectDurationMs: projectMs,
          )
        : stickerTrimByEndHandle(
            layer: layer,
            trimStartMs: current.trimStartMs,
            trimEndMs: current.trimEndMs,
            timelineStartMs: current.timelineStartMs,
            deltaTimelineMs: deltaMs,
            projectDurationMs: projectMs,
          );
    setState(() {
      _stickerTrimOverrides[layer.id] = next;
    });
    _publishLiveSticker(_displayStickerLayer(layer));
  }

  void _onStickerTrimHandleEnd(StickerLayer layer) {
    if (_draggingStickerLayerId != layer.id) return;
    final current = _stickerTrimState(layer);
    _draggingStickerLayerId = null;
    unawaited(_persistStickerTrim(layer.id, current));
  }

  void _onStickerTrimHandleCancel(StickerLayer layer) {
    if (_draggingStickerLayerId != layer.id) return;
    _draggingStickerLayerId = null;
    setState(() {
      _stickerTrimOverrides.remove(layer.id);
    });
    _clearLiveSticker(layer.id);
  }

  Future<void> _persistStickerTrim(
    String layerId,
    ({int trimStartMs, int trimEndMs, int timelineStartMs, int durationMs}) trim,
  ) async {
    final ok = await ref.read(editorActionProvider.notifier).applyStickerTrim(
          projectId: widget.projectId,
          layerId: layerId,
          timelineStartMs: trim.timelineStartMs,
          trimStartMs: trim.trimStartMs,
          trimEndMs: trim.trimEndMs,
          durationMs: trim.durationMs,
        );
    if (!mounted) return;
    _clearLiveSticker(layerId);
    if (!ok) {
      setState(() {
        _stickerTrimOverrides.remove(layerId);
      });
    }
  }

  void _showTextContextMenu(BuildContext context, TextLayer layer) {
    _selectText(layer.id);
    final home = context.editorHomeTheme;
    
    showMenu(
      context: context,
      position: const RelativeRect.fromLTRB(
        100, 
        100, 
        100, 
        100,
      ),
      items: [
        PopupMenuItem<String>(
          value: 'duplicate',
          child: Row(
            children: [
              Icon(Icons.content_copy, color: home.brandTextColor, size: 18),
              const SizedBox(width: 12),
              Text('Duplicate', style: TextStyle(color: home.brandTextColor)),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'split',
          child: Row(
            children: [
              Icon(Icons.cut, color: home.brandTextColor, size: 18),
              const SizedBox(width: 12),
              Text('Split at Playhead', style: TextStyle(color: home.brandTextColor)),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete, color: Colors.red, size: 18),
              SizedBox(width: 12),
              Text('Delete', style: TextStyle(color: Colors.red)),
            ],
          ),
        ),
      ],
    ).then((value) async {
      if (value == null) return;
      
      switch (value) {
        case 'duplicate':
          await ref.read(editorActionProvider.notifier).duplicateTextLayer(
                projectId: widget.projectId,
                layerId: layer.id,
              );
          break;
        case 'split':
          final playheadMs = _timelineMsFromScroll();
          await ref.read(editorActionProvider.notifier).splitTextLayer(
                projectId: widget.projectId,
                layerId: layer.id,
                playheadTimelineMs: playheadMs,
              );
          break;
        case 'delete':
          await ref.read(editorActionProvider.notifier).deleteTextLayer(
                projectId: widget.projectId,
                layerId: layer.id,
              );
          break;
      }
    });
  }

  void _showStickerContextMenu(BuildContext context, StickerLayer layer) {
    _selectSticker(layer.id);
    final home = context.editorHomeTheme;

    showMenu(
      context: context,
      position: const RelativeRect.fromLTRB(100, 100, 100, 100),
      items: [
        PopupMenuItem<String>(
          value: 'duplicate',
          child: Row(
            children: [
              Icon(Icons.content_copy, color: home.brandTextColor, size: 18),
              const SizedBox(width: 12),
              Text('Duplicate', style: TextStyle(color: home.brandTextColor)),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'front',
          child: Row(
            children: [
              Icon(Icons.flip_to_front, color: home.brandTextColor, size: 18),
              const SizedBox(width: 12),
              Text('Bring to Front', style: TextStyle(color: home.brandTextColor)),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'forward',
          child: Row(
            children: [
              Icon(Icons.keyboard_arrow_up, color: home.brandTextColor, size: 18),
              const SizedBox(width: 12),
              Text('Bring Forward', style: TextStyle(color: home.brandTextColor)),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'backward',
          child: Row(
            children: [
              Icon(Icons.keyboard_arrow_down, color: home.brandTextColor, size: 18),
              const SizedBox(width: 12),
              Text('Send Backward', style: TextStyle(color: home.brandTextColor)),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'back',
          child: Row(
            children: [
              Icon(Icons.flip_to_back, color: home.brandTextColor, size: 18),
              const SizedBox(width: 12),
              Text('Send to Back', style: TextStyle(color: home.brandTextColor)),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'delete',
          child: Row(
            children: [
              Icon(Icons.delete, color: Colors.red, size: 18),
              SizedBox(width: 12),
              Text('Delete', style: TextStyle(color: Colors.red)),
            ],
          ),
        ),
      ],
    ).then((value) async {
      if (value == null) return;
      switch (value) {
        case 'duplicate':
          await ref.read(editorActionProvider.notifier).duplicateStickerLayer(
                projectId: widget.projectId,
                layerId: layer.id,
              );
          break;
        case 'front':
          await ref.read(editorActionProvider.notifier).reorderOverlay(
                projectId: widget.projectId,
                overlayId: layer.id,
                op: OverlayOrderOp.bringToFront,
              );
          break;
        case 'forward':
          await ref.read(editorActionProvider.notifier).reorderOverlay(
                projectId: widget.projectId,
                overlayId: layer.id,
                op: OverlayOrderOp.bringForward,
              );
          break;
        case 'backward':
          await ref.read(editorActionProvider.notifier).reorderOverlay(
                projectId: widget.projectId,
                overlayId: layer.id,
                op: OverlayOrderOp.sendBackward,
              );
          break;
        case 'back':
          await ref.read(editorActionProvider.notifier).reorderOverlay(
                projectId: widget.projectId,
                overlayId: layer.id,
                op: OverlayOrderOp.sendToBack,
              );
          break;
        case 'delete':
          await ref.read(editorActionProvider.notifier).deleteStickerLayer(
                projectId: widget.projectId,
                layerId: layer.id,
              );
          break;
      }
    });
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
    final clip = clips[mapped.clipIndex];
    final playback = ref.read(editorPlaybackProvider.notifier);
    playback.scrubToSourceMs(
      mapped.sourceMs,
      clipId: clip.id,
      playheadTimelineMs: timelineMs,
    );
    final selected = ref.read(selectedClipIndexProvider(widget.projectId));
    if (mapped.clipIndex != selected) {
      ref.read(selectedClipIndexProvider(widget.projectId).notifier).state =
          mapped.clipIndex;
    }
  }

  void _followPlayback(int playheadMs) {
    if (_userScrolling || _draggingAudio || _draggingTextLayerId != null || !_scroll.hasClients) return;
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
    final originalMuted = ref
            .watch(editorProjectProvider(widget.projectId))
            .asData
            ?.value
            .originalAudioMuted ??
        false;
    final playbackPosition = ref.watch(
      editorPlaybackProvider.select((s) => s.position),
    );
    final selected = ref.watch(selectedClipIndexProvider(widget.projectId));
    final selectedAudioId =
        ref.watch(selectedAudioTrackIdProvider(widget.projectId));
    final selectedTextId =
        ref.watch(selectedTextLayerIdProvider(widget.projectId));
    final selectedStickerId =
        ref.watch(selectedStickerLayerIdProvider(widget.projectId));
    final clips = widget.clips;
    final audioTracks = widget.audioTracks;
    final textLayers = widget.textLayers;
    final stickerLayers = widget.stickerLayers;
    final videoMs = clips.fold<int>(0, (sum, c) => sum + c.visibleDurationMs);
    final musicEndMs = widget.showAudioLanes
        ? audioTracks.fold<int>(0, (maxMs, track) {
            final start = _effectiveAudioStartMs(track);
            final end = start +
                audioTimelineSpanMs(track, videoEndMs: videoMs);
            return end > maxMs ? end : maxMs;
          })
        : 0;
    final textEndMs = textLayers.fold<int>(0, (maxMs, layer) {
      final end = layer.timelineEndMs;
      return end > maxMs ? end : maxMs;
    });
    final stickerEndMs = stickerLayers.fold<int>(0, (maxMs, layer) {
      final end = layer.timelineEndMs;
      return end > maxMs ? end : maxMs;
    });
    final timelineMs = math.max(videoMs, math.max(musicEndMs, math.max(textEndMs, stickerEndMs)));
    final trackWidth = timelineWidthForMs(timelineMs > 0 ? timelineMs : 1000);
    final safeIndex = clips.isEmpty ? 0 : selected.clamp(0, clips.length - 1);
    var playheadMs = 0;
    if (clips.isNotEmpty) {
      if (_scroll.hasClients) {
        playheadMs =
            _timelineMsFromScroll().clamp(0, math.max(0, videoMs)).toInt();
      } else {
        final clip = clips[safeIndex];
        playheadMs = videoSourceToTimelineMs(
          clip: clip,
          sourceMs: playbackPosition.inMilliseconds,
        )
            .clamp(0, timelineMs > 0 ? timelineMs : 0)
            .toInt();
      }
    }

    ref.listen<EditorPlaybackState>(editorPlaybackProvider, (_, next) {
      if (_userScrolling || _draggingAudio || _draggingTextLayerId != null || !next.isPlaying) return;
      final clip = widget.clips.isEmpty
          ? null
          : widget.clips[ref
              .read(selectedClipIndexProvider(widget.projectId))
              .clamp(0, widget.clips.length - 1)];
      if (clip == null) return;
      final ms = videoSourceToTimelineMs(
        clip: clip,
        sourceMs: next.position.inMilliseconds,
      )
          .clamp(0, math.max(0, videoMs))
          .toInt();
      _followPlayback(ms);
    });

    final originalSelected =
        ref.watch(selectedOriginalAudioProvider(widget.projectId));
    final expandedAudio = ref.watch(audioLanesExpandedProvider);
    final originalLaneCount =
        clips.isNotEmpty && expandedAudio ? 1 : 0;
    final highlightId = ref.watch(highlightedAudioTrackIdProvider);
    final musicTracks =
        audioTracks.where((t) => t.lane != 1).toList(growable: false);
    final voiceTracks =
        audioTracks.where((t) => t.lane == 1).toList(growable: false);
    final musicLaneCount = widget.showAudioLanes
        ? (expandedAudio ? (voiceTracks.isNotEmpty ? 2 : 1) : 0)
        : 0;
    // Collapsed bar is 12px plus a 4px gap above it.
    final collapsedAudioH =
        widget.showAudioLanes && !expandedAudio ? 16.0 : 0.0;
    final textLaneCount = textLayers.isNotEmpty ? 1 : 0; // Single TEXT track
    final stickerLaneCount = stickerLayers.isNotEmpty ? 1 : 0; // Single STICKER track
    const rulerHeight = 16.0;
    const videoHeaderHeight = 20.0; // VIDEO track header
    const originalBlockH = 56.0;
    final audioBlockH = expandedAudio ? 56.0 : 0.0;
    final laneHeight = videoHeaderHeight + 36.0 + // VIDEO track (header + filmstrip)
        (originalLaneCount * originalBlockH) +
        (musicLaneCount * audioBlockH) +
        collapsedAudioH +
        (textLaneCount * 56.0) +
        (stickerLaneCount * 56.0) +
        rulerHeight;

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
                muted: originalMuted,
                onTap: () {
                  unawaited(
                    ref.read(editorActionProvider.notifier).updateOriginalAudio(
                          projectId: widget.projectId,
                          muted: !originalMuted,
                        ),
                  );
                },
                color: home.actionLabelColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: clips.isEmpty &&
                        (!widget.showAudioLanes)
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
                                  if (_programmaticScroll || _draggingAudio) {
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
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                        Column(
                                          children: [
                                            // VIDEO track header
                                            SizedBox(
                                              height: 20,
                                              child: Align(
                                                alignment: Alignment.centerLeft,
                                                child: Padding(
                                                  padding: const EdgeInsets.only(left: 4),
                                                  child: Text(
                                                    'VIDEO',
                                                    style: TextStyle(
                                                      color: home.actionLabelColor.withValues(alpha: 0.6),
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w700,
                                                      letterSpacing: 0.5,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            // VIDEO filmstrip
                                            SizedBox(
                                              height: 36,
                                              width: trackWidth,
                                              child: ClipRect(
                                                child: _FilmstripTrack(
                                                  projectId: widget.projectId,
                                                  clips: clips,
                                                  showMuteBadge: originalMuted,
                                                  onClipTap: widget.onVideoClipTap,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (widget.showAudioLanes &&
                                            !expandedAudio)
                                          GestureDetector(
                                            onTap: () => ref
                                                .read(
                                                  audioLanesExpandedProvider
                                                      .notifier,
                                                )
                                                .state = true,
                                            child: Container(
                                              height: 12,
                                              width: trackWidth,
                                              margin:
                                                  const EdgeInsets.only(top: 4),
                                              decoration: BoxDecoration(
                                                color: home.actionVideoColor
                                                    .withValues(alpha: 0.45),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                            ),
                                          ),
                                        if (clips.isNotEmpty && expandedAudio)
                                          Column(
                                            children: [
                                              SizedBox(
                                                height: 20,
                                                child: Align(
                                                  alignment: Alignment.centerLeft,
                                                  child: Padding(
                                                    padding: const EdgeInsets.only(left: 4),
                                                    child: Text(
                                                      'TRACK 1  ORIGINAL',
                                                      style: TextStyle(
                                                        color: home.actionLabelColor.withValues(alpha: 0.6),
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.w700,
                                                        letterSpacing: 0.5,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              SizedBox(
                                                height: 36,
                                                width: trackWidth,
                                                child: Stack(
                                                  clipBehavior: Clip.none,
                                                  children: [
                                                    Positioned(
                                                      left: 0,
                                                      top: 4,
                                                      width: trackWidth,
                                                      height: 32,
                                                      child: GestureDetector(
                                                        behavior:
                                                            HitTestBehavior.opaque,
                                                        onTap: _selectOriginalAudio,
                                                        child: _AudioLane(
                                                          label: originalMuted
                                                              ? 'Original audio  muted'
                                                              : 'Original audio',
                                                          color: home
                                                              .actionLabelColor,
                                                          textColor:
                                                              home.brandTextColor,
                                                          shadowColor:
                                                              home.createCardColor,
                                                          accentColor:
                                                              home.linkTextColor,
                                                          isSelected:
                                                              originalSelected,
                                                          originalKey:
                                                              originalAudioWaveformKey(
                                                            clips.map(
                                                              (c) => (
                                                                path: c.sourcePath,
                                                                start: c.trimStartMs,
                                                                end: c.effectiveTrimEndMs,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        if (widget.showAudioLanes &&
                                            expandedAudio)
                                          Column(
                                            children: [
                                              SizedBox(
                                                height: 20,
                                                child: Align(
                                                  alignment: Alignment.centerLeft,
                                                  child: Padding(
                                                    padding: const EdgeInsets.only(left: 4),
                                                    child: Text(
                                                      'TRACK 1  MUSIC',
                                                      style: TextStyle(
                                                        color: home.actionLabelColor.withValues(alpha: 0.6),
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.w700,
                                                        letterSpacing: 0.5,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              SizedBox(
                                                height: 36,
                                                width: trackWidth,
                                                child: musicTracks.isEmpty
                                                    ? Align(
                                                        alignment: Alignment.centerLeft,
                                                        child: Padding(
                                                          padding: const EdgeInsets.only(left: 8, top: 8),
                                                          child: Text(
                                                            'Extracted / music clips',
                                                            style: TextStyle(
                                                              color: home.actionLabelColor.withValues(alpha: 0.55),
                                                              fontSize: 11,
                                                            ),
                                                          ),
                                                        ),
                                                      )
                                                    : Stack(
                                                  clipBehavior: Clip.none,
                                                  children: [
                                                    for (final track in musicTracks)
                                                      _placedAudioClip(
                                                        track: track,
                                                        home: home,
                                                        isSelected:
                                                            selectedAudioId ==
                                                                track.id,
                                                        highlighted:
                                                            highlightId ==
                                                                track.id,
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        if (widget.showAudioLanes &&
                                            expandedAudio &&
                                            voiceTracks.isNotEmpty)
                                          Column(
                                            children: [
                                              SizedBox(
                                                height: 20,
                                                child: Align(
                                                  alignment: Alignment.centerLeft,
                                                  child: Padding(
                                                    padding: const EdgeInsets.only(left: 4),
                                                    child: Text(
                                                      'TRACK 2  VOICE',
                                                      style: TextStyle(
                                                        color: home.actionLabelColor.withValues(alpha: 0.6),
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.w700,
                                                        letterSpacing: 0.5,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              SizedBox(
                                                height: 36,
                                                width: trackWidth,
                                                child: Stack(
                                                  clipBehavior: Clip.none,
                                                  children: [
                                                    for (final track in voiceTracks)
                                                      _placedAudioClip(
                                                        track: track,
                                                        home: home,
                                                        isSelected:
                                                            selectedAudioId ==
                                                                track.id,
                                                        highlighted:
                                                            highlightId ==
                                                                track.id,
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        if (textLayers.isNotEmpty)
                                          Column(
                                            children: [
                                              // TEXT track header
                                              SizedBox(
                                                height: 20,
                                                child: Align(
                                                  alignment: Alignment.centerLeft,
                                                  child: Padding(
                                                    padding: const EdgeInsets.only(left: 4),
                                                    child: Text(
                                                      'TEXT',
                                                      style: TextStyle(
                                                        color: home.actionLabelColor.withValues(alpha: 0.6),
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.w700,
                                                        letterSpacing: 0.5,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              // TEXT track lanes
                                              SizedBox(
                                                height: 36,
                                                child: Stack(
                                                  clipBehavior: Clip.none,
                                                  children: [
                                                    for (final layer in textLayers)
                                                      Builder(
                                                        builder: (context) {
                                                          final display = _displayLayer(layer);
                                                          final geometry =
                                                              textTimelineGeometry(
                                                            timelineStartMs:
                                                                display.timelineStartMs,
                                                            visibleDurationMs:
                                                                display.visibleDurationMs,
                                                          );
                                                          final selected =
                                                              selectedTextId == layer.id;
                                                          final trimMode = widget.textTrimMode && selected;
                                                          return Positioned(
                                                            left: geometry.leftPx,
                                                            top: 2,
                                                            width: geometry.widthPx,
                                                            height: 32,
                                                            child: Stack(
                                                              clipBehavior: Clip.none,
                                                              children: [
                                                                Positioned.fill(
                                                                  child: GestureDetector(
                                                                    behavior: HitTestBehavior.opaque,
                                                                    onTap: () => _selectText(layer.id),
                                                                    onLongPress: () => _showTextContextMenu(context, layer),
                                                                    onHorizontalDragStart:
                                                                        trimMode ? null : (_) => _onTextDragStart(layer),
                                                                    onHorizontalDragUpdate: trimMode
                                                                        ? null
                                                                        : (details) => _onTextDragUpdate(layer, details.delta.dx),
                                                                    onHorizontalDragEnd:
                                                                        trimMode ? null : (_) => _onTextDragEnd(layer),
                                                                    onHorizontalDragCancel:
                                                                        trimMode ? null : () => _onTextDragCancel(layer),
                                                                    child: _TextLane(
                                                                      label: display.text,
                                                                      color: home.actionPhotoColor,
                                                                      textColor: home.brandTextColor,
                                                                      shadowColor: home.createCardColor,
                                                                      accentColor: home.linkTextColor,
                                                                      isSelected: selected,
                                                                    ),
                                                                  ),
                                                                ),
                                                                if (trimMode) ...[
                                                                  _TextTrimHandle(
                                                                    left: true,
                                                                    color: home.linkTextColor,
                                                                    onDragStart: () => _onTextTrimHandleStart(layer),
                                                                    onDragUpdate: (dx) =>
                                                                        _onTextTrimHandleUpdate(layer, start: true, dx: dx),
                                                                    onDragEnd: () => _onTextTrimHandleEnd(layer),
                                                                    onDragCancel: () => _onTextTrimHandleCancel(layer),
                                                                  ),
                                                                  _TextTrimHandle(
                                                                    left: false,
                                                                    color: home.linkTextColor,
                                                                    onDragStart: () => _onTextTrimHandleStart(layer),
                                                                    onDragUpdate: (dx) =>
                                                                        _onTextTrimHandleUpdate(layer, start: false, dx: dx),
                                                                    onDragEnd: () => _onTextTrimHandleEnd(layer),
                                                                    onDragCancel: () => _onTextTrimHandleCancel(layer),
                                                                  ),
                                                                ],
                                                              ],
                                                            ),
                                                          );
                                                        },
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        if (stickerLayers.isNotEmpty)
                                          Column(
                                            children: [
                                              // STICKER track header
                                              SizedBox(
                                                height: 20,
                                                child: Align(
                                                  alignment: Alignment.centerLeft,
                                                  child: Padding(
                                                    padding: const EdgeInsets.only(left: 4),
                                                    child: Text(
                                                      'STICKER',
                                                      style: TextStyle(
                                                        color: home.actionLabelColor.withValues(alpha: 0.6),
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.w700,
                                                        letterSpacing: 0.5,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              // STICKER track lanes
                                              SizedBox(
                                                height: 36,
                                                child: Stack(
                                                  clipBehavior: Clip.none,
                                                  children: [
                                                    for (final layer in stickerLayers)
                                                      Builder(
                                                        builder: (context) {
                                                          final display = _displayStickerLayer(layer);
                                                          final geometry =
                                                              stickerTimelineGeometry(
                                                            timelineStartMs:
                                                                display.timelineStartMs,
                                                            visibleDurationMs:
                                                                display.visibleDurationMs,
                                                          );
                                                          final selected =
                                                              selectedStickerId == layer.id;
                                                          final trimMode =
                                                              widget.stickerTrimMode && selected;
                                                          final startLabel =
                                                              formatPreciseDurationMs(geometry.startMs);
                                                          final endLabel =
                                                              formatPreciseDurationMs(geometry.endMs);
                                                          final durationLabel =
                                                              formatPreciseDurationMs(
                                                            display.visibleDurationMs,
                                                          );
                                                          return Positioned(
                                                            left: geometry.leftPx,
                                                            top: 2,
                                                            width: geometry.widthPx,
                                                            height: 32,
                                                            child: Stack(
                                                              clipBehavior: Clip.none,
                                                              children: [
                                                                Positioned.fill(
                                                                  child: GestureDetector(
                                                                    behavior: HitTestBehavior.opaque,
                                                                    onTap: () => _selectSticker(layer.id),
                                                                    onLongPress: () =>
                                                                        _showStickerContextMenu(
                                                                      context,
                                                                      layer,
                                                                    ),
                                                                    onHorizontalDragStart:
                                                                        (_) => _onStickerDragStart(layer),
                                                                    onHorizontalDragUpdate:
                                                                        (details) => _onStickerDragUpdate(
                                                                              layer,
                                                                              details.delta.dx,
                                                                            ),
                                                                    onHorizontalDragEnd:
                                                                        (_) => _onStickerDragEnd(layer),
                                                                    onHorizontalDragCancel:
                                                                        () => _onStickerDragCancel(layer),
                                                                    child: _StickerLane(
                                                                      label: selected
                                                                          ? '${display.glyph ?? (display.isGif ? 'GIF' : '🎉')}  $durationLabel  $startLabel–$endLabel'
                                                                          : '${display.glyph ?? (display.isGif ? 'GIF' : '🎉')} $durationLabel',
                                                                      color: const Color(0xFF8B5CF6),
                                                                      textColor: home.brandTextColor,
                                                                      shadowColor: home.createCardColor,
                                                                      accentColor: home.linkTextColor,
                                                                      isSelected: selected,
                                                                    ),
                                                                  ),
                                                                ),
                                                                if (trimMode) ...[
                                                                  _StickerTrimHandle(
                                                                    left: true,
                                                                    color: home.linkTextColor,
                                                                    onDragStart: () =>
                                                                        _onStickerTrimHandleStart(layer),
                                                                    onDragUpdate: (dx) =>
                                                                        _onStickerTrimHandleUpdate(
                                                                      layer,
                                                                      start: true,
                                                                      dx: dx,
                                                                    ),
                                                                    onDragEnd: () =>
                                                                        _onStickerTrimHandleEnd(layer),
                                                                    onDragCancel: () =>
                                                                        _onStickerTrimHandleCancel(layer),
                                                                  ),
                                                                  _StickerTrimHandle(
                                                                    left: false,
                                                                    color: home.linkTextColor,
                                                                    onDragStart: () =>
                                                                        _onStickerTrimHandleStart(layer),
                                                                    onDragUpdate: (dx) =>
                                                                        _onStickerTrimHandleUpdate(
                                                                      layer,
                                                                      start: false,
                                                                      dx: dx,
                                                                    ),
                                                                    onDragEnd: () =>
                                                                        _onStickerTrimHandleEnd(layer),
                                                                    onDragCancel: () =>
                                                                        _onStickerTrimHandleCancel(layer),
                                                                  ),
                                                                ],
                                                              ],
                                                            ),
                                                          );
                                                        },
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ],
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

class _AudioTrimHandle extends StatelessWidget {
  const _AudioTrimHandle({
    required this.left,
    required this.color,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onDragCancel,
  });

  final bool left;
  final Color color;
  final VoidCallback onDragStart;
  final ValueChanged<double> onDragUpdate;
  final VoidCallback onDragEnd;
  final VoidCallback onDragCancel;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left ? -6 : null,
      right: left ? null : -6,
      top: 0,
      bottom: 0,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => onDragStart(),
        onHorizontalDragUpdate: (details) => onDragUpdate(details.delta.dx),
        onHorizontalDragEnd: (_) => onDragEnd(),
        onHorizontalDragCancel: onDragCancel,
        child: Container(
          width: 14,
          alignment: Alignment.center,
          child: Container(
            width: 4,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }
}

class _TextTrimHandle extends StatelessWidget {
  const _TextTrimHandle({
    required this.left,
    required this.color,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onDragCancel,
  });

  final bool left;
  final Color color;
  final VoidCallback onDragStart;
  final ValueChanged<double> onDragUpdate;
  final VoidCallback onDragEnd;
  final VoidCallback onDragCancel;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left ? -6 : null,
      right: left ? null : -6,
      top: 0,
      bottom: 0,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => onDragStart(),
        onHorizontalDragUpdate: (details) => onDragUpdate(details.delta.dx),
        onHorizontalDragEnd: (_) => onDragEnd(),
        onHorizontalDragCancel: onDragCancel,
        child: Container(
          width: 14,
          alignment: Alignment.center,
          child: Container(
            width: 4,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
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

class _AudioLane extends ConsumerWidget {
  const _AudioLane({
    required this.label,
    required this.color,
    required this.textColor,
    required this.shadowColor,
    required this.accentColor,
    required this.isSelected,
    this.sliceKey,
    this.originalKey,
  });

  final String label;
  final Color color;
  final Color textColor;
  final Color shadowColor;
  final Color accentColor;
  final bool isSelected;
  final WaveformSliceKey? sliceKey;
  final String? originalKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Float32List? peaks;
    if (sliceKey != null) {
      peaks = ref.watch(waveformSliceProvider(sliceKey!)).valueOrNull;
    } else if (originalKey != null && originalKey!.isNotEmpty) {
      peaks = ref.watch(originalAudioWaveformKeyProvider(originalKey!)).valueOrNull;
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isSelected ? accentColor : color.withValues(alpha: 0.5),
          width: isSelected ? 2 : 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _AudioWaveformPainter(
                  color: color,
                  peaks: peaks,
                ),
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

class _TextLane extends StatelessWidget {
  const _TextLane({
    required this.label,
    required this.color,
    required this.textColor,
    required this.shadowColor,
    required this.accentColor,
    required this.isSelected,
  });

  final String label;
  final Color color;
  final Color textColor;
  final Color shadowColor;
  final Color accentColor;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isSelected ? accentColor : color.withValues(alpha: 0.5),
          width: isSelected ? 2 : 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          children: [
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

class _StickerTrimHandle extends StatelessWidget {
  const _StickerTrimHandle({
    required this.left,
    required this.color,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onDragCancel,
  });

  final bool left;
  final Color color;
  final VoidCallback onDragStart;
  final ValueChanged<double> onDragUpdate;
  final VoidCallback onDragEnd;
  final VoidCallback onDragCancel;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: left ? -6 : null,
      right: left ? null : -6,
      top: 0,
      bottom: 0,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => onDragStart(),
        onHorizontalDragUpdate: (details) => onDragUpdate(details.delta.dx),
        onHorizontalDragEnd: (_) => onDragEnd(),
        onHorizontalDragCancel: onDragCancel,
        child: Container(
          width: 14,
          alignment: Alignment.center,
          child: Container(
            width: 4,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }
}

class _StickerLane extends StatelessWidget {
  const _StickerLane({
    required this.label,
    required this.color,
    required this.textColor,
    required this.shadowColor,
    required this.accentColor,
    required this.isSelected,
  });

  final String label;
  final Color color;
  final Color textColor;
  final Color shadowColor;
  final Color accentColor;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isSelected ? accentColor : color.withValues(alpha: 0.5),
          width: isSelected ? 2 : 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(
          children: [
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
  _AudioWaveformPainter({
    required this.color,
    this.peaks,
  });

  final Color color;
  final Float32List? peaks;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final paint = Paint()
      ..color = color.withValues(alpha: 0.9)
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;

    final barCount = math.max(8, (size.width / 3.5).floor());
    final data = peaks;
    final samples = (data != null && data.isNotEmpty)
        ? resamplePeaks(data, barCount)
        : null;

    for (var i = 0; i < barCount; i++) {
      final t = i / barCount;
      final amplitude = samples != null
          ? samples[i].clamp(0.05, 1.0)
          : (0.15 + 0.1 * ((i * 17) % 5) / 5); // quiet placeholder while loading
      final h = amplitude * size.height * 0.92;
      final x = t * size.width + 1;
      final top = (size.height - h) / 2;
      canvas.drawLine(Offset(x, top), Offset(x, top + h), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _AudioWaveformPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.peaks != peaks;
  }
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
    this.onClipTap,
  });

  final String projectId;
  final List<VideoClip> clips;
  final bool showMuteBadge;
  final ValueChanged<int>? onClipTap;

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
                  ref
                      .read(selectedAudioTrackIdProvider(projectId).notifier)
                      .state = null;
                  ref
                      .read(selectedOriginalAudioProvider(projectId).notifier)
                      .state = false;
                  ref.read(audioLanesExpandedProvider.notifier).state = false;
                  onClipTap?.call(index);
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
                                    color: Colors.black.withValues(alpha: 0.35),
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
