// Playback handle so the InShot-style control bar can play/pause the preview.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../utils/timeline_layout.dart';

/// Live playback snapshot for the editor chrome.
@immutable
class EditorPlaybackState {
  const EditorPlaybackState({
    this.isReady = false,
    this.isPlaying = false,
    this.isScrubbing = false,
    this.position = Duration.zero,
    this.trimStart = Duration.zero,
    this.trimEnd = Duration.zero,
  });

  final bool isReady;
  final bool isPlaying;
  final bool isScrubbing;
  final Duration position;
  final Duration trimStart;
  final Duration trimEnd;

  EditorPlaybackState copyWith({
    bool? isReady,
    bool? isPlaying,
    bool? isScrubbing,
    Duration? position,
    Duration? trimStart,
    Duration? trimEnd,
  }) {
    return EditorPlaybackState(
      isReady: isReady ?? this.isReady,
      isPlaying: isPlaying ?? this.isPlaying,
      isScrubbing: isScrubbing ?? this.isScrubbing,
      position: position ?? this.position,
      trimStart: trimStart ?? this.trimStart,
      trimEnd: trimEnd ?? this.trimEnd,
    );
  }
}

/// Binds the active [VideoPlayerController] from [EditorVideoPreview].
class EditorPlaybackNotifier extends StateNotifier<EditorPlaybackState> {
  EditorPlaybackNotifier() : super(const EditorPlaybackState());

  VideoPlayerController? _controller;
  VoidCallback? _listener;
  bool _scrubbing = false;
  bool _scrubTickerActive = false;
  double _volumeBeforeScrub = 1;
  int? _targetScrubMs;
  int? _lastSeekMs;

  /// Attaches [controller] and trim bounds for chrome controls.
  Future<void> bind({
    required VideoPlayerController controller,
    required int trimStartMs,
    required int trimEndMs,
  }) async {
    _detachListener();
    _controller = controller;
    _lastSeekMs = null;
    _listener = () {
      final c = _controller;
      if (c == null || !c.value.isInitialized) return;
      if (_scrubbing) return;
      state = state.copyWith(
        isReady: true,
        isPlaying: c.value.isPlaying,
        isScrubbing: false,
        position: c.value.position,
        trimStart: Duration(milliseconds: trimStartMs),
        trimEnd: Duration(milliseconds: trimEndMs),
      );
    };
    controller.addListener(_listener!);
    _listener!();
    if (_scrubbing && _targetScrubMs != null) {
      _kickScrubTicker();
    }
  }

  /// Updates trim bounds without rebinding the controller.
  void updateTrim({required int trimStartMs, required int trimEndMs}) {
    state = state.copyWith(
      trimStart: Duration(milliseconds: trimStartMs),
      trimEnd: Duration(milliseconds: trimEndMs),
    );
  }

  /// Clears binding when the preview disposes.
  void unbind(VideoPlayerController? controller) {
    if (controller != null && !identical(controller, _controller)) return;
    _detachListener();
    _controller = null;
    state = EditorPlaybackState(isScrubbing: _scrubbing);
  }

  void _detachListener() {
    if (_controller != null && _listener != null) {
      _controller!.removeListener(_listener!);
    }
    _listener = null;
  }

  /// Finger went down on the timeline — mute and take over the decoder.
  void beginScrub() {
    if (_scrubbing) return;
    _scrubbing = true;
    final c = _controller;
    if (c != null && c.value.isInitialized) {
      _volumeBeforeScrub = c.value.volume;
      // ignore: discarded_futures
      c.setVolume(0);
      // Keep decoder hot so every seek paints (no await — don't block drag).
      if (!c.value.isPlaying) {
        // ignore: discarded_futures
        c.play();
      }
    }
    state = state.copyWith(isScrubbing: true, isPlaying: false);
    _kickScrubTicker();
  }

  /// Stores [sourceMs] for the next bound controller (clip switch while scrubbing).
  void queueScrubToSourceMs(int sourceMs) {
    _targetScrubMs = sourceMs;
  }

  /// Timeline moved — preview should show [sourceMs] immediately while dragging.
  void scrubToSourceMs(int sourceMs) {
    _targetScrubMs = sourceMs;
    if (!_scrubbing) {
      beginScrub();
    }
    _pushSeekNow();
    _kickScrubTicker();
  }

  /// Finger lifted — freeze on the last frame and restore volume.
  Future<void> endScrub() async {
    _scrubbing = false;
    _scrubTickerActive = false;
    final c = _controller;
    final target = _targetScrubMs;
    if (c == null || !c.value.isInitialized || target == null) {
      state = state.copyWith(isScrubbing: false, isPlaying: false);
      return;
    }
    final ms = _clampedSourceMs(c, target);
    try {
      await c.seekTo(Duration(milliseconds: ms));
      await c.pause();
      await c.setVolume(_volumeBeforeScrub);
    } catch (_) {
      // Controller swapped while settling.
    }
    if (!identical(_controller, c)) return;
    _lastSeekMs = ms;
    state = state.copyWith(
      isReady: true,
      isPlaying: false,
      isScrubbing: false,
      position: Duration(milliseconds: ms),
    );
  }

  void _kickScrubTicker() {
    if (_scrubTickerActive || !_scrubbing) return;
    _scrubTickerActive = true;
    SchedulerBinding.instance.scheduleFrameCallback(_onScrubTick);
  }

  void _onScrubTick(Duration _) {
    if (!_scrubbing) {
      _scrubTickerActive = false;
      return;
    }
    _pushSeekNow();
    SchedulerBinding.instance.scheduleFrameCallback(_onScrubTick);
  }

  /// Fire-and-forget seek — never await while dragging (that caused "update on stop").
  void _pushSeekNow() {
    final c = _controller;
    final target = _targetScrubMs;
    if (!_scrubbing || c == null || !c.value.isInitialized || target == null) {
      return;
    }
    final ms = _clampedSourceMs(c, target);
    if (_lastSeekMs != null && (ms - _lastSeekMs!).abs() < 12) return;
    _lastSeekMs = ms;
    // ignore: discarded_futures
    c.setVolume(0);
    if (!c.value.isPlaying) {
      // ignore: discarded_futures
      c.play();
    }
    // ignore: discarded_futures
    c.seekTo(Duration(milliseconds: ms));
  }

  int _clampedSourceMs(VideoPlayerController c, int sourceMs) {
    return clampScrubSourceMs(
      sourceMs: sourceMs,
      trimStartMs: state.trimStart.inMilliseconds,
      trimEndMs: state.trimEnd.inMilliseconds,
      durationMs: c.value.duration.inMilliseconds,
    );
  }

  /// Toggles play/pause within trim bounds.
  Future<void> togglePlayPause() async {
    if (_scrubbing) {
      await endScrub();
    }
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    if (c.value.isPlaying) {
      await c.pause();
      return;
    }
    final start = state.trimStart;
    final end = state.trimEnd;
    final pos = c.value.position;
    if (pos < start || pos >= end) {
      await c.seekTo(start);
    }
    await c.play();
  }

  @override
  void dispose() {
    _detachListener();
    _controller = null;
    super.dispose();
  }
}

/// Scoped playback for the open editor session.
final editorPlaybackProvider =
    StateNotifierProvider.autoDispose<EditorPlaybackNotifier, EditorPlaybackState>(
  (ref) => EditorPlaybackNotifier(),
);

/// Which bottom tool panel is open (`null` = none).
enum EditorTool {
  edit,
  canvas,
  audio,
  sticker,
  text,
  effect,
  filter,
  pip,
}

/// Currently selected editor tool (InShot-style strip).
final selectedEditorToolProvider =
    StateProvider.autoDispose<EditorTool?>((ref) => null);

/// Local mute toggle for the selected clip (UI until audio engine lands).
final clipMutedProvider =
    StateProvider.autoDispose.family<bool, String>((ref, projectId) => false);
