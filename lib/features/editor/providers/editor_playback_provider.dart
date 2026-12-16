// Playback handle so the InShot-style control bar can play/pause the preview.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../../projects/models/video_clip.dart';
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
    this.scrubRevision = 0,
    this.playheadTimelineMs = 0,
  });

  final bool isReady;
  final bool isPlaying;
  final bool isScrubbing;
  final Duration position;
  final Duration trimStart;
  final Duration trimEnd;

  /// Increments after a completed scrub seek so the preview can rebuild.
  final int scrubRevision;

  /// Global timeline playhead (ms). Updated during scrub so audio can follow.
  final int playheadTimelineMs;

  EditorPlaybackState copyWith({
    bool? isReady,
    bool? isPlaying,
    bool? isScrubbing,
    Duration? position,
    Duration? trimStart,
    Duration? trimEnd,
    int? scrubRevision,
    int? playheadTimelineMs,
  }) {
    return EditorPlaybackState(
      isReady: isReady ?? this.isReady,
      isPlaying: isPlaying ?? this.isPlaying,
      isScrubbing: isScrubbing ?? this.isScrubbing,
      position: position ?? this.position,
      trimStart: trimStart ?? this.trimStart,
      trimEnd: trimEnd ?? this.trimEnd,
      scrubRevision: scrubRevision ?? this.scrubRevision,
      playheadTimelineMs: playheadTimelineMs ?? this.playheadTimelineMs,
    );
  }
}

/// Binds the active [VideoPlayerController] from [EditorVideoPreview].
class EditorPlaybackNotifier extends StateNotifier<EditorPlaybackState> {
  EditorPlaybackNotifier() : super(const EditorPlaybackState());

  /// Seek/play futures can complete after the provider is disposed; writing
  /// state then throws a StateError, so drop late writes.
  @override
  set state(EditorPlaybackState value) {
    if (!mounted) return;
    super.state = value;
  }

  VideoPlayerController? _controller;
  VoidCallback? _listener;
  String? _boundClipId;
  int _bindGeneration = 0;
  bool _scrubbing = false;
  bool _resumeAfterScrub = false;
  bool _sequencePlaying = false;
  double _volumeBeforeScrub = 1;
  /// True while video is muted only for scrub (not user mix mute).
  bool _mutedForScrub = false;
  String? _targetClipId;
  int? _targetScrubMs;
  int? _appliedScrubMs;
  Future<void>? _seekLoop;
  int _clipTimelineStartMs = 0;
  int _trimStartBoundMs = 0;
  double _playbackSpeed = 1.0;
  /// Last Riverpod publish during play — throttle to ~30 UI fps.
  int _lastPublishedPlayMs = -1;
  int _lastPublishedAtMs = 0;

  /// Source ms to seek when the next clip binds after a transition advance.
  int? _resumeSourceMs;

  /// Remember where the next clip should start after a live transition.
  void setNextClipResumeSourceMs(int? sourceMs) {
    _resumeSourceMs = sourceMs;
  }

  /// Consumes a one-shot resume position for the next [bind].
  int? takeNextClipResumeSourceMs() {
    final ms = _resumeSourceMs;
    _resumeSourceMs = null;
    return ms;
  }

  /// Attaches [controller] and trim bounds for chrome controls.
  Future<void> bind({
    required VideoPlayerController controller,
    required int trimStartMs,
    required int trimEndMs,
    String? clipId,
    int timelineStartMs = 0,
    double playbackSpeed = 1.0,
  }) async {
    _detachListener();
    _bindGeneration++;
    _controller = controller;
    _boundClipId = clipId;
    _appliedScrubMs = null;
    _clipTimelineStartMs = timelineStartMs;
    _trimStartBoundMs = trimStartMs;
    _playbackSpeed = playbackSpeed <= 0 ? 1.0 : playbackSpeed;
    _listener = () {
      final c = _controller;
      if (c == null || !c.value.isInitialized) return;
      if (_scrubbing) return;
      final sourceMs = c.value.position.inMilliseconds;
      final playing = c.value.isPlaying || _sequencePlaying;
      final timelineMs = _timelineFromSource(sourceMs);
      if (state.isReady &&
          state.isPlaying == playing &&
          !state.isScrubbing &&
          state.position.inMilliseconds == sourceMs &&
          state.playheadTimelineMs == timelineMs) {
        return;
      }
      // While playing, don't push every decoder tick — cuts timeline/overlay rebuilds.
      if (playing) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final moved = (sourceMs - _lastPublishedPlayMs).abs();
        final waited = now - _lastPublishedAtMs;
        if (moved < 32 && waited < 33 && state.isPlaying) {
          return;
        }
        _lastPublishedPlayMs = sourceMs;
        _lastPublishedAtMs = now;
      }
      state = state.copyWith(
        isReady: true,
        isPlaying: playing,
        isScrubbing: false,
        position: c.value.position,
        trimStart: Duration(milliseconds: trimStartMs),
        trimEnd: Duration(milliseconds: trimEndMs),
        playheadTimelineMs: timelineMs,
      );
    };
    controller.addListener(_listener!);
    // Always mark ready as soon as a live controller is attached so play
    // cannot stay stuck disabled across clip re-inits / scrub races.
    if (controller.value.isInitialized) {
      state = state.copyWith(
        isReady: true,
        isScrubbing: _scrubbing,
        trimStart: Duration(milliseconds: trimStartMs),
        trimEnd: Duration(milliseconds: trimEndMs),
      );
    }
    if (!_scrubbing) {
      _listener!();
    }
    if (_scrubbing && _targetScrubMs != null) {
      _scheduleLatestSeek();
    } else if (_sequencePlaying && !controller.value.isPlaying) {
      unawaited(controller.play());
    }
  }

  int _timelineFromSource(int sourceMs) {
    final speed = _playbackSpeed <= 0 ? 1.0 : _playbackSpeed;
    final local = ((sourceMs - _trimStartBoundMs) / speed).round();
    final ms = _clipTimelineStartMs + local;
    return ms < 0 ? 0 : ms;
  }

  /// True while play should continue across clip switches.
  bool get sequencePlaying => _sequencePlaying;

  /// Keep playing into the next timeline clip.
  void markSequencePlaying() {
    _sequencePlaying = true;
  }

  /// Stop sequence play (pause or last clip ended).
  void markSequenceStopped() {
    _sequencePlaying = false;
  }

  /// Updates trim bounds without rebinding the controller.
  void updateTrim({required int trimStartMs, required int trimEndMs}) {
    if (state.trimStart.inMilliseconds == trimStartMs &&
        state.trimEnd.inMilliseconds == trimEndMs) {
      return;
    }
    state = state.copyWith(
      trimStart: Duration(milliseconds: trimStartMs),
      trimEnd: Duration(milliseconds: trimEndMs),
    );
  }

  /// Clears binding when the preview disposes or swaps controllers.
  void unbind(VideoPlayerController? controller) {
    if (controller != null && !identical(controller, _controller)) return;
    _bindGeneration++;
    _detachListener();
    _controller = null;
    _boundClipId = null;
    _appliedScrubMs = null;
    state = EditorPlaybackState(
      isReady: false,
      isScrubbing: _scrubbing,
      isPlaying: _sequencePlaying && !_scrubbing,
      scrubRevision: state.scrubRevision,
      playheadTimelineMs: state.playheadTimelineMs,
    );
  }

  void _detachListener() {
    if (_controller != null && _listener != null) {
      _controller!.removeListener(_listener!);
    }
    _listener = null;
  }

  /// Keeps scrub restore volume aligned with the project mix (not play defaults).
  void syncVolumeBaseline(double volume) {
    if (_scrubbing || _mutedForScrub) return;
    final next = volume.clamp(0.0, 1.0);
    if (next.isNaN || next.isInfinite) return;
    _volumeBeforeScrub = next;
  }

  /// Finger went down on the timeline — mute, pause, and take over seeking.
  void beginScrub() {
    if (_scrubbing) return;
    _scrubbing = true;
    final c = _controller;
    _resumeAfterScrub = state.isPlaying || (c?.value.isPlaying ?? false);
    _sequencePlaying = false;
    if (c != null && c.value.isInitialized) {
      _volumeBeforeScrub = c.value.volume;
      _mutedForScrub = true;
      unawaited(c.setVolume(0));
      if (c.value.isPlaying) {
        unawaited(c.pause());
      }
    }
    state = state.copyWith(isScrubbing: true, isPlaying: false);
  }

  Future<void> _restoreVolumeAfterScrub(VideoPlayerController c) async {
    if (!_mutedForScrub) return;
    try {
      await c.setVolume(_volumeBeforeScrub.clamp(0.0, 1.0));
    } catch (_) {}
    _mutedForScrub = false;
  }

  /// Stores [sourceMs] for the next bound controller (clip switch while scrubbing).
  void queueScrubToSourceMs(int sourceMs) {
    _targetScrubMs = sourceMs;
  }

  /// Timeline moved — preview should show [sourceMs] on [clipId].
  void scrubToSourceMs(
    int sourceMs, {
    String? clipId,
    int? playheadTimelineMs,
  }) {
    if (clipId != null) {
      _targetClipId = clipId;
    }
    _targetScrubMs = sourceMs;
    if (!_scrubbing) {
      beginScrub();
    }
    if (playheadTimelineMs != null) {
      state = state.copyWith(
        isScrubbing: true,
        isPlaying: false,
        playheadTimelineMs: playheadTimelineMs < 0 ? 0 : playheadTimelineMs,
      );
    }
    _scheduleLatestSeek();
  }

  /// Finger lifted — apply the last requested frame, then restore play if needed.
  Future<void> endScrub() async {
    final shouldResume = _resumeAfterScrub;
    _scheduleLatestSeek();
    final pending = _seekLoop;
    if (pending != null) {
      try {
        await pending.timeout(const Duration(milliseconds: 700));
      } on TimeoutException {
        // Fall through and clear scrub anyway.
      }
    }
    final c = _controller;
    final target = _targetScrubMs;
    final gen = _bindGeneration;
    if (c != null &&
        c.value.isInitialized &&
        target != null &&
        _clipMatchesTarget()) {
      try {
        await _seekOnController(
          c,
          gen,
          _clampedSourceMs(c, target),
          waitForFrame: true,
        ).timeout(const Duration(milliseconds: 500));
      } on TimeoutException {
        // Ignore — still clear scrub below.
      }
    }
    _scrubbing = false;
    final live = _controller;
    if (live == null || !live.value.isInitialized) {
      state = state.copyWith(
        isReady: false,
        isScrubbing: false,
        isPlaying: false,
      );
      return;
    }
    try {
      await _restoreVolumeAfterScrub(live);
      if (shouldResume) {
        _sequencePlaying = true;
        await live.play();
      } else {
        _sequencePlaying = false;
        await live.pause();
      }
    } catch (_) {}
    if (!identical(_controller, live)) return;
    state = state.copyWith(
      isReady: true,
      isPlaying: shouldResume,
      isScrubbing: false,
      position: live.value.position,
      playheadTimelineMs: _timelineFromSource(live.value.position.inMilliseconds),
      scrubRevision: state.scrubRevision + 1,
    );
  }

  void _scheduleLatestSeek() {
    _seekLoop ??= _drainLatestSeek().whenComplete(() {
      _seekLoop = null;
      if (!_scrubbing) return;
      if (_hasPendingTarget()) {
        _scheduleLatestSeek();
      }
    });
  }

  bool _clipMatchesTarget() {
    final targetId = _targetClipId;
    final boundId = _boundClipId;
    if (targetId == null || boundId == null) return true;
    return targetId == boundId;
  }

  bool _hasPendingTarget() {
    final c = _controller;
    final target = _targetScrubMs;
    if (c == null || !c.value.isInitialized || target == null) return false;
    if (!_clipMatchesTarget()) return false;
    return _appliedScrubMs != _clampedSourceMs(c, target);
  }

  /// One in-flight seek at a time; always applies the latest [_targetScrubMs].
  Future<void> _drainLatestSeek() async {
    while (_scrubbing) {
      final c = _controller;
      final target = _targetScrubMs;
      final gen = _bindGeneration;
      if (c == null || !c.value.isInitialized || target == null) {
        return;
      }
      if (!_clipMatchesTarget()) {
        return;
      }
      if (c.value.isPlaying) {
        try {
          await c.pause();
        } catch (_) {
          return;
        }
        if (!_stillBound(c, gen) || !_scrubbing) return;
      }
      final ms = _clampedSourceMs(c, target);
      if (_appliedScrubMs == ms) {
        return;
      }
      final ok = await _seekOnController(c, gen, ms, waitForFrame: false);
      if (!ok) return;
    }
  }

  Future<bool> _seekOnController(
    VideoPlayerController c,
    int gen,
    int ms, {
    bool waitForFrame = false,
  }) async {
    try {
      await c.seekTo(Duration(milliseconds: ms));
    } catch (_) {
      return false;
    }
    if (!_stillBound(c, gen)) return false;
    // Mid-scrub: skip buffer wait so the seek loop can chase the finger.
    // Final settle (endScrub / programmatic) still waits for a presented frame.
    if (waitForFrame) {
      await _waitUntilSeekPresented(c, gen);
      if (!_stillBound(c, gen)) return false;
    }
    if (_targetScrubMs != null &&
        _clipMatchesTarget() &&
        _clampedSourceMs(c, _targetScrubMs!) != ms) {
      // Newer timestamp arrived; do not publish this stale seek.
      return true;
    }
    _appliedScrubMs = ms;
    // Avoid notifying on tiny scrub jitter (<1 frame @30fps).
    final prevMs = state.position.inMilliseconds;
    if (_scrubbing && (ms - prevMs).abs() < 33 && state.isScrubbing) {
      return true;
    }
    state = state.copyWith(
      isReady: true,
      isPlaying: false,
      isScrubbing: _scrubbing,
      position: Duration(milliseconds: ms),
      // Only bump revision when settled — mid-drag rebuild spam hurts FPS.
      scrubRevision: waitForFrame ? state.scrubRevision + 1 : state.scrubRevision,
    );
    return true;
  }

  bool _stillBound(VideoPlayerController c, int gen) {
    return identical(_controller, c) && gen == _bindGeneration;
  }

  /// Wait for ExoPlayer/AVPlayer to leave buffering after seekTo.
  ///
  /// [VideoPlayerController.seekTo] returns when the platform method returns,
  /// which is before the decoded frame is on the texture.
  /// Caps wait so a stuck buffer cannot freeze play forever.
  Future<void> _waitUntilSeekPresented(
    VideoPlayerController c,
    int gen,
  ) async {
    if (!_stillBound(c, gen)) return;
    if (!c.value.isBuffering) {
      await Future<void>.value();
      if (!_stillBound(c, gen) || !c.value.isBuffering) return;
    }
    final done = Completer<void>();
    late final VoidCallback listener;
    listener = () {
      if (done.isCompleted) return;
      if (!_stillBound(c, gen) || !c.value.isBuffering) {
        c.removeListener(listener);
        done.complete();
      }
    };
    c.addListener(listener);
    if (!c.value.isBuffering && !done.isCompleted) {
      c.removeListener(listener);
      done.complete();
    }
    try {
      await done.future.timeout(const Duration(milliseconds: 180));
    } on TimeoutException {
      if (!done.isCompleted) {
        c.removeListener(listener);
        done.complete();
      }
    }
  }

  int _clampedSourceMs(VideoPlayerController c, int sourceMs) {
    return clampScrubSourceMs(
      sourceMs: sourceMs,
      trimStartMs: state.trimStart.inMilliseconds,
      trimEndMs: state.trimEnd.inMilliseconds,
      durationMs: c.value.duration.inMilliseconds,
    );
  }

  /// Clears a stuck scrub lock without awaiting platform seeks.
  void forceClearScrub() {
    if (!_scrubbing && !state.isScrubbing && !_mutedForScrub) return;
    _scrubbing = false;
    _resumeAfterScrub = false;
    final c = _controller;
    if (c != null && c.value.isInitialized && _mutedForScrub) {
      try {
        unawaited(c.setVolume(_volumeBeforeScrub.clamp(0.0, 1.0)));
      } catch (_) {}
      _mutedForScrub = false;
    }
    state = state.copyWith(
      isReady: c != null && c.value.isInitialized,
      isScrubbing: false,
      isPlaying: false,
    );
  }

  /// Toggles play/pause within trim bounds.
  Future<void> togglePlayPause() async {
    if (_scrubbing || state.isScrubbing) {
      try {
        await endScrub().timeout(const Duration(milliseconds: 900));
      } on TimeoutException {
        forceClearScrub();
      } catch (_) {
        forceClearScrub();
      }
    }
    // Recover from any leftover scrub lock (e.g. record playhead seek).
    if (_scrubbing || state.isScrubbing) {
      forceClearScrub();
    }

    final c = _controller;
    if (c == null || !c.value.isInitialized) {
      state = state.copyWith(isReady: false, isPlaying: false, isScrubbing: false);
      return;
    }
    state = state.copyWith(isReady: true, isScrubbing: false);

    try {
      if (c.value.isPlaying) {
        _sequencePlaying = false;
        await c.pause();
        if (!identical(_controller, c)) return;
        state = state.copyWith(isReady: true, isPlaying: false);
        return;
      }
      _sequencePlaying = true;
      final start = state.trimStart;
      final end = state.trimEnd;
      final pos = c.value.position;
      if (pos < start || pos >= end) {
        await c.seekTo(start);
      }
      // Never rewrite mix volume here — scrub mute is restored above / in
      // forceClearScrub, and the preview owns originalPlaybackVolume.
      await _restoreVolumeAfterScrub(c);
      await c.play();
      if (!identical(_controller, c)) return;
      state = state.copyWith(isReady: true, isPlaying: true);
    } catch (_) {
      _sequencePlaying = false;
      if (identical(_controller, c)) {
        state = state.copyWith(isReady: true, isPlaying: false);
      }
    }
  }

  /// Moves the playhead to [timelineMs] without locking scrub mode.
  ///
  /// Used by record elapsed ticks and other programmatic seeks. Finger-drag
  /// scrubbing on the timeline still uses [beginScrub] / [endScrub].
  Future<void> seekPlayheadToTimelineMs({
    required List<VideoClip> clips,
    required int timelineMs,
  }) async {
    final ms = timelineMs < 0 ? 0 : timelineMs;
    if (clips.isEmpty) {
      state = state.copyWith(playheadTimelineMs: ms);
      return;
    }

    // Never leave a permanent scrub lock from programmatic seeks.
    if (_scrubbing) {
      forceClearScrub();
    }

    final mapped = clipSourceAtTimelineMs(clips, ms);
    final clip = clips[mapped.clipIndex];
    _targetClipId = clip.id;
    _targetScrubMs = mapped.sourceMs;
    state = state.copyWith(playheadTimelineMs: ms);

    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    // Only seek when the bound controller is the mapped clip.
    if (_boundClipId != null && _boundClipId != clip.id) return;

    final gen = _bindGeneration;
    final clamped = _clampedSourceMs(c, mapped.sourceMs);
    try {
      await c.seekTo(Duration(milliseconds: clamped));
    } catch (_) {
      return;
    }
    if (!_stillBound(c, gen)) return;
    _appliedScrubMs = clamped;
    state = state.copyWith(
      isReady: true,
      position: Duration(milliseconds: clamped),
      playheadTimelineMs: ms,
      scrubRevision: state.scrubRevision + 1,
    );
  }

  /// Whether the play control should accept taps (bound decoder ready).
  bool get canTogglePlay {
    final c = _controller;
    return c != null && c.value.isInitialized;
  }

  /// Re-enables play after reverse / tool flows that may leave scrub or ready stuck.
  void recoverPlayback() {
    _scrubbing = false;
    _resumeAfterScrub = false;
    final c = _controller;
    if (c == null || !c.value.isInitialized) {
      state = state.copyWith(
        isReady: false,
        isScrubbing: false,
        isPlaying: false,
      );
      return;
    }
    if (_mutedForScrub) {
      try {
        unawaited(c.setVolume(_volumeBeforeScrub.clamp(0.0, 1.0)));
      } catch (_) {}
      _mutedForScrub = false;
    }
    state = state.copyWith(
      isReady: true,
      isScrubbing: false,
      isPlaying: c.value.isPlaying || _sequencePlaying,
      position: c.value.position,
      playheadTimelineMs: _timelineFromSource(c.value.position.inMilliseconds),
    );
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
///
/// [edit] is the Crop tool (existing id — do not rename).
/// [pip] opens the picture-in-picture panel on the tool strip.
enum EditorTool {
  edit,
  canvas,
  /// Selected-clip actions (reverse, cutout, stabilize, …).
  clip,
  audio,
  sticker,
  text,
  effect,
  filter,
  pip,
  speed,
  transition,
  ai,
  /// Clip volume (opens Audio → Volume).
  volume,
  /// Clip rotate subpanel (same as Clip → Rotate).
  rotate,
  /// Reverse selected clip.
  reverse,
  /// Freeze-frame at playhead.
  freeze,
  /// Duplicate selected clip.
  duplicate,
  /// Stabilize selected clip.
  stabilize,
  /// Clip opacity 0–100%.
  opacity,
  /// Capture playhead frame to album.
  capture,
  /// Toggle edit focus between main clip and PIP.
  switchFocus,
  /// Clip shape mask (circle, heart, …).
  mask,
  /// Precut: Trim · Cut · Split.
  precut,
  /// Replace clip media from gallery.
  replace,
  /// Voice Effect CHARACTER + HOT packs.
  voiceEffect,
  /// Canvas letterbox Background (Blur / Color / Gradient).
  background,
  more,
}

/// Currently selected editor tool (InShot-style strip).
final selectedEditorToolProvider =
    StateProvider.autoDispose<EditorTool?>((ref) => null);
