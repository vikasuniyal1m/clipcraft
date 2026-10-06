// Video preview pane — plays the selected timeline clip within trim bounds.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../../projects/models/clip_transition.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/models/pip_layer.dart';
import '../../projects/models/preview_look.dart';
import '../../projects/models/sticker.dart' as sticker_model;
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../../projects/models/video_clip.dart';
import '../../../core/api/api_result.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../export/utils/pip_export_mapper.dart';
import '../models/filter_catalog.dart';
import '../providers/editor_action_provider.dart';
import '../providers/editor_playback_provider.dart';
import '../providers/editor_provider.dart';
import '../../projects/providers/projects_provider.dart';
import '../utils/clip_continuity.dart';
import '../utils/speed_curve.dart';
import '../utils/text_fonts.dart';
import '../utils/timeline_layout.dart';
import 'editor_crop_panel.dart';
import 'playhead_synced_gif.dart';
import 'sticker_blend_layer.dart';

/// What happened when the playhead reached the end of a clip.
enum _AdvanceOutcome {
  /// Still on this clip — either nothing follows, or the sequence is stopped.
  none,

  /// A different decoder took over; the caller must pause the old one.
  handedOff,

  /// The same decoder kept running across a plain cut. Do not pause it.
  continued,
}

/// Plays [clip] inside the project canvas (controls live in [EditorPlaybackBar]).
class EditorVideoPreview extends ConsumerStatefulWidget {
  /// Creates a preview for [clip] on [project] canvas.
  const EditorVideoPreview({
    super.key,
    required this.project,
    required this.clip,
    this.nextClip,
    this.cropOverride,
    this.ignoreClipCrop = false,
  });

  /// Parent project (canvas aspect ratio).
  final EditorProject project;

  /// Clip to preview.
  final VideoClip clip;

  /// Following timeline clip — used for live transition preview.
  final VideoClip? nextClip;

  /// Live crop draft while the Crop tool is open.
  final CropDraft? cropOverride;

  /// When true (Canvas tool), skip clip crop so only canvas scale/pan applies.
  final bool ignoreClipCrop;

  @override
  ConsumerState<EditorVideoPreview> createState() =>
      _EditorVideoPreviewState();
}

class _EditorVideoPreviewState extends ConsumerState<EditorVideoPreview> {
  VideoPlayerController? _controller;
  VideoPlayerController? _nextController;
  Object? _initError;
  int _trimStartMs = 0;
  int _trimEndMs = 0;
  bool _advancing = false;
  double _lastAppliedPlaybackSpeed = 1.0;

  /// Bumps on every main-clip init so overlapping async inits cannot wipe a newer player.
  int _controllerGen = 0;

  /// Bumps on every next-clip warmup init.
  int _nextControllerGen = 0;

  /// Clip id currently decoded by [_controller]. Advance is only allowed when
  /// this matches [widget.clip.id] — otherwise reverse→next handoff skips a clip.
  String? _boundClipId;

  /// Clip id warmed in [_nextController] for seamless promote / soft dissolve.
  String? _nextBoundClipId;

  /// Clip id already rewound to its in-point in [_nextController]. Seeks are
  /// issued once per warmup: re-seeking every tick flushes the decoder and
  /// the audio track, which starves the clip that is actually on screen.
  String? _nextPrimedClipId;

  /// Clip id we already asked [_nextController] to start playing.
  String? _nextPlayingClipId;

  /// Soft hard-cut blend window when no export transition is set (ms).
  static const int _kSoftCutMs = 280;

  @override
  void initState() {
    super.initState();
    _initController(widget.clip, _effectiveTrim(widget.clip));
    unawaited(_initNextController(widget.nextClip));
  }

  @override
  void didUpdateWidget(covariant EditorVideoPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clip.id != widget.clip.id ||
        oldWidget.clip.sourcePath != widget.clip.sourcePath ||
        oldWidget.clip.playbackSourcePath != widget.clip.playbackSourcePath ||
        oldWidget.clip.reversed != widget.clip.reversed ||
        oldWidget.clip.reversedCachePath != widget.clip.reversedCachePath) {
      // Already promoted the warmed next decoder — skip full re-init flash.
      if (_boundClipId == widget.clip.id &&
          _controller != null &&
          _controller!.value.isInitialized) {
        _advancing = false;
        unawaited(_initNextController(widget.nextClip));
        return;
      }
      // Stop end-of-clip ticks from the previous (e.g. reverse) decoder while
      // the next clip is still loading — otherwise we skip that next clip.
      _controller?.removeListener(_onPlaybackTick);
      _boundClipId = null;
      _advancing = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _initController(widget.clip, _effectiveTrim(widget.clip));
        unawaited(_initNextController(widget.nextClip));
      });
      return;
    }
    if (oldWidget.nextClip?.id != widget.nextClip?.id ||
        oldWidget.nextClip?.sourcePath != widget.nextClip?.sourcePath ||
        oldWidget.nextClip?.playbackSourcePath !=
            widget.nextClip?.playbackSourcePath ||
        oldWidget.nextClip?.trimStartMs != widget.nextClip?.trimStartMs ||
        oldWidget.clip.transitionType != widget.clip.transitionType ||
        oldWidget.clip.transitionDurationMs !=
            widget.clip.transitionDurationMs ||
        oldWidget.nextClip?.speed != widget.nextClip?.speed ||
        oldWidget.nextClip?.speedCurve != widget.nextClip?.speedCurve ||
        oldWidget.nextClip?.speedCurveMid !=
            widget.nextClip?.speedCurveMid ||
        oldWidget.nextClip?.reversed != widget.nextClip?.reversed) {
      unawaited(_initNextController(widget.nextClip));
    }
    if (oldWidget.clip.speed != widget.clip.speed ||
        oldWidget.clip.speedCurve != widget.clip.speedCurve ||
        oldWidget.clip.speedCurveMid != widget.clip.speedCurveMid) {
      unawaited(_applyClipSpeed(widget.clip));
    }
    // Trim bound updates are applied after the frame from [build].
    if (oldWidget.project.originalPlaybackVolume !=
            widget.project.originalPlaybackVolume ||
        oldWidget.project.originalAudioMuted !=
            widget.project.originalAudioMuted) {
      _scheduleOriginalVolume();
    }
  }

  void _scheduleOriginalVolume() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _applyOriginalVolume();
    });
  }

  void _applyOriginalVolume() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (ref.read(editorPlaybackProvider).isScrubbing) return;
    final vol = resolveOriginalPlaybackVolume(
      widget.project,
      ref.read(liveMixDraftProvider),
    );
    if (vol.isNaN || vol.isInfinite) return;
    ref.read(editorPlaybackProvider.notifier).syncVolumeBaseline(vol);
    if ((controller.value.volume - vol).abs() < 0.001) return;
    try {
      unawaited(controller.setVolume(vol));
    } catch (_) {}
  }

  Future<void> _applyPlaybackSpeed(
    VideoPlayerController controller,
    VideoClip clip,
  ) async {
    if (!controller.value.isInitialized) return;
    final span = clip.trimmedSourceDurationMs;
    final origin = clip.playsReversedBake ? 0 : clip.trimStartMs;
    final progress = span <= 0
        ? 0.0
        : ((controller.value.position.inMilliseconds - origin) / span)
            .clamp(0.0, 1.0);
    final speed = videoClipInstantSpeed(clip, progress);
    try {
      await controller.setPlaybackSpeed(speed);
      _lastAppliedPlaybackSpeed = speed;
    } catch (_) {}
  }

  Future<void> _applyClipSpeed(VideoClip clip) async {
    final controller = _controller;
    if (controller == null) return;
    await _applyPlaybackSpeed(controller, clip);
    await ref.read(editorPlaybackProvider.notifier).bind(
          controller: controller,
          trimStartMs: _trimStartMs,
          trimEndMs: _trimEndMs,
          clipId: clip.id,
          timelineStartMs: clip.timelineStartMs,
          playbackSpeed: videoClipSpeedFactor(clip),
        );
  }

  ({int startMs, int endMs}) _effectiveTrim(VideoClip clip) {
    final preview = ref.read(trimPreviewProvider(clip.id));
    if (preview != null) {
      return clampTrimRange(
        clip: clip,
        startMs: preview.startMs,
        endMs: preview.endMs,
      );
    }
    if (clip.playsReversedBake) {
      final span = clip.trimmedSourceDurationMs;
      return (startMs: 0, endMs: span < 0 ? 0 : span);
    }
    return (
      startMs: clip.trimStartMs,
      endMs: clip.effectiveTrimEndMs,
    );
  }

  bool _isActiveControllerGen(int gen) =>
      mounted && gen == _controllerGen;

  bool _isActiveNextControllerGen(int gen) =>
      mounted && gen == _nextControllerGen;

  /// Loads [clip] without dropping the current player until the new one is ready.
  /// Overlapping calls are ignored via [_controllerGen] so play never stays stuck.
  Future<void> _initController(
    VideoClip clip,
    ({int startMs, int endMs}) trim,
  ) async {
    final gen = ++_controllerGen;

    final file = File(clip.playbackSourcePath);
    if (!file.existsSync()) {
      if (!_isActiveControllerGen(gen)) return;
      // Keep the previous player (and play button) if we already have one.
      if (_controller != null) return;
      setState(() => _initError = 'Video file is missing.');
      return;
    }

    final controller = VideoPlayerController.file(
      file,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );

    try {
      await controller.initialize().timeout(const Duration(seconds: 20));
      if (!_isActiveControllerGen(gen)) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(false);
      await _applyPlaybackSpeed(controller, clip);
      try {
        await controller.setVolume(0);
      } catch (_) {}
      if (!_isActiveControllerGen(gen)) {
        await controller.dispose();
        return;
      }

      // Reverse bake duration often differs a few ms from the trim span.
      // Use the real file length so playback does not freeze before advance.
      var boundTrim = trim;
      if (clip.playsReversedBake) {
        final bakedMs = controller.value.duration.inMilliseconds;
        final endMs = bakedMs > 80 ? bakedMs : trim.endMs;
        boundTrim = (startMs: 0, endMs: endMs);
      }

      final scrubbing = ref.read(editorPlaybackProvider).isScrubbing;
      if (!scrubbing) {
        final resume = ref
            .read(editorPlaybackProvider.notifier)
            .takeNextClipResumeSourceMs();
        final seekMs = (resume ?? boundTrim.startMs)
            .clamp(
              boundTrim.startMs,
              math.max(boundTrim.startMs, boundTrim.endMs - 1),
            )
            .toInt();
        await controller.seekTo(Duration(milliseconds: seekMs));
        if (!_isActiveControllerGen(gen)) {
          await controller.dispose();
          return;
        }
        final sequence =
            ref.read(editorPlaybackProvider.notifier).sequencePlaying;
        if (!sequence) {
          await controller.play();
          await controller.pause();
        }
      }
      if (!_isActiveControllerGen(gen)) {
        await controller.dispose();
        return;
      }

      if (!ref.read(editorPlaybackProvider).isScrubbing) {
        final vol = resolveOriginalPlaybackVolume(
          widget.project,
          ref.read(liveMixDraftProvider),
        );
        try {
          await controller.setVolume(vol);
          ref.read(editorPlaybackProvider.notifier).syncVolumeBaseline(vol);
        } catch (_) {}
      }
      if (!_isActiveControllerGen(gen)) {
        await controller.dispose();
        return;
      }

      // Swap only after the new controller is ready so isReady never drops.
      final old = _controller;
      old?.removeListener(_onPlaybackTick);
      controller.addListener(_onPlaybackTick);
      _trimStartMs = boundTrim.startMs;
      _trimEndMs = boundTrim.endMs;
      _controller = controller;
      _boundClipId = clip.id;
      _advancing = false;
      _initError = null;

      // Drop any leftover scrub lock from record / timeline before binding.
      final playback = ref.read(editorPlaybackProvider.notifier);
      if (ref.read(editorPlaybackProvider).isScrubbing) {
        playback.forceClearScrub();
      }

      await playback.bind(
            controller: controller,
            trimStartMs: boundTrim.startMs,
            trimEndMs: boundTrim.endMs,
            clipId: clip.id,
            timelineStartMs: clip.timelineStartMs,
            playbackSpeed: videoClipSpeedFactor(clip),
          );
      playback.recoverPlayback();

      if (old != null) {
        // bind() already replaced the notifier controller; just free the old one.
        unawaited(old.dispose());
      }
      if (_isActiveControllerGen(gen)) {
        setState(() {});
      }
    } catch (error) {
      await controller.dispose();
      if (!_isActiveControllerGen(gen)) return;
      // Failed re-init: keep the previous player if it still works.
      if (_controller != null) {
        try {
          ref.read(editorPlaybackProvider.notifier).recoverPlayback();
        } catch (_) {}
        return;
      }
      setState(() {
        _controller = null;
        _initError = error;
      });
    }
  }

  Future<void> _initNextController(VideoClip? next) async {
    final gen = ++_nextControllerGen;

    // A continuous cut is handled by the running decoder, so warming a second
    // one only burns a codec instance and stalls the clip that is on screen.
    if (next != null && clipsAreContinuous(current: widget.clip, next: next)) {
      final old = _nextController;
      _nextController = null;
      _nextBoundClipId = null;
      _nextPrimedClipId = null;
      _nextPlayingClipId = null;
      if (old != null) unawaited(old.dispose());
      if (_isActiveNextControllerGen(gen) && mounted) setState(() {});
      return;
    }

    if (next == null) {
      final old = _nextController;
      _nextController = null;
      _nextBoundClipId = null;
      _nextPrimedClipId = null;
      _nextPlayingClipId = null;
      if (old != null) unawaited(old.dispose());
      if (_isActiveNextControllerGen(gen) && mounted) setState(() {});
      return;
    }

    // Already warm for this clip.
    if (_nextBoundClipId == next.id &&
        _nextController != null &&
        _nextController!.value.isInitialized) {
      return;
    }

    final file = File(next.playbackSourcePath);
    if (!file.existsSync()) {
      if (!_isActiveNextControllerGen(gen)) return;
      final old = _nextController;
      _nextController = null;
      _nextBoundClipId = null;
      _nextPrimedClipId = null;
      _nextPlayingClipId = null;
      if (old != null) unawaited(old.dispose());
      return;
    }

    final controller = VideoPlayerController.file(
      file,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    try {
      await controller.initialize().timeout(const Duration(seconds: 20));
      if (!_isActiveNextControllerGen(gen)) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(false);
      await _applyPlaybackSpeed(controller, next);
      try {
        await controller.setVolume(0);
      } catch (_) {}
      if (!_isActiveNextControllerGen(gen)) {
        await controller.dispose();
        return;
      }
      final seekMs = next.playsReversedBake ? 0 : next.trimStartMs;
      await controller.seekTo(Duration(milliseconds: seekMs));
      await controller.pause();
      if (!_isActiveNextControllerGen(gen) || widget.nextClip?.id != next.id) {
        await controller.dispose();
        return;
      }
      final old = _nextController;
      _nextController = controller;
      _nextBoundClipId = next.id;
      // Warmup already parked the decoder on the in-point.
      _nextPrimedClipId = next.id;
      _nextPlayingClipId = null;
      if (old != null) unawaited(old.dispose());
      if (mounted) setState(() {});
    } catch (_) {
      await controller.dispose();
    }
  }

  /// Instantly switches to a pre-warmed next decoder (no loading flash).
  Future<void> _promoteNextController({
    required VideoClip nextClip,
    required VideoPlayerController incoming,
  }) async {
    final gen = ++_controllerGen;
    final old = _controller;
    old?.removeListener(_onPlaybackTick);

    if (identical(_nextController, incoming)) {
      _nextController = null;
      _nextBoundClipId = null;
      _nextPrimedClipId = null;
      _nextPlayingClipId = null;
    }

    var startMs = nextClip.playsReversedBake ? 0 : nextClip.trimStartMs;
    var endMs = nextClip.playsReversedBake
        ? nextClip.trimmedSourceDurationMs
        : nextClip.effectiveTrimEndMs;
    if (nextClip.playsReversedBake) {
      final baked = incoming.value.duration.inMilliseconds;
      if (baked > 80) endMs = baked;
    }

    final playback = ref.read(editorPlaybackProvider.notifier);
    final resume = playback.takeNextClipResumeSourceMs();
    final livePos = incoming.value.position.inMilliseconds;
    // Prefer the live soft-blend position so we don't jump or skip.
    final seekMs = (resume ??
            ((livePos >= startMs && livePos < endMs - 50) ? livePos : startMs))
        .clamp(startMs, math.max(startMs, endMs - 1))
        .toInt();
    try {
      if ((incoming.value.position.inMilliseconds - seekMs).abs() > 50) {
        await incoming.seekTo(Duration(milliseconds: seekMs));
      }
      await _applyPlaybackSpeed(incoming, nextClip);
      final vol = resolveOriginalPlaybackVolume(
        widget.project,
        ref.read(liveMixDraftProvider),
      );
      if (!ref.read(editorPlaybackProvider).isScrubbing) {
        await incoming.setVolume(vol);
        ref.read(editorPlaybackProvider.notifier).syncVolumeBaseline(vol);
      }
      if (playback.sequencePlaying) {
        await incoming.play();
      } else {
        await incoming.pause();
      }
    } catch (_) {}

    if (!mounted || gen != _controllerGen) {
      await incoming.dispose();
      return;
    }

    incoming.addListener(_onPlaybackTick);
    _controller = incoming;
    _boundClipId = nextClip.id;
    _trimStartMs = startMs;
    _trimEndMs = endMs;
    _advancing = false;
    _initError = null;

    await playback.bind(
      controller: incoming,
      trimStartMs: startMs,
      trimEndMs: endMs,
      clipId: nextClip.id,
      timelineStartMs: nextClip.timelineStartMs,
      playbackSpeed: videoClipSpeedFactor(nextClip),
    );
    playback.recoverPlayback();

    if (old != null) unawaited(old.dispose());
    if (mounted) setState(() {});
  }

  _AdvanceOutcome _tryAdvanceToNextClip() {
    if (_advancing) return _AdvanceOutcome.handedOff;
    // Decoder must belong to the clip currently shown — critical after reverse.
    if (_boundClipId == null || _boundClipId != widget.clip.id) {
      return _AdvanceOutcome.none;
    }
    if (!ref.read(editorPlaybackProvider.notifier).sequencePlaying) {
      return _AdvanceOutcome.none;
    }
    final clips = widget.project.videoClips;
    final current = clips.indexWhere((c) => c.id == widget.clip.id);
    final next = nextVideoClipIndex(clips: clips, currentIndex: current);
    if (next == null) {
      ref.read(editorPlaybackProvider.notifier).markSequenceStopped();
      return _AdvanceOutcome.none;
    }
    final nextClip = clips[next];
    final playback = ref.read(editorPlaybackProvider.notifier);

    // A plain cut inside one media file: run straight through it. Tearing the
    // decoder down and building another one per piece is what stalls playback
    // after Cut on beat, where pieces can be a few hundred milliseconds long.
    if (clipsAreContinuous(current: widget.clip, next: nextClip)) {
      _adoptContinuousClip(nextClip);
      ref.read(selectedClipIndexProvider(widget.project.id).notifier).state =
          next;
      return _AdvanceOutcome.continued;
    }
    // After a dissolve window the next clip was already shown for [window] ms —
    // resume there so the handoff does not jump back to the in-point.
    if (widget.clip.hasExportTransition) {
      final window = clampTransitionDurationMs(
        requestedMs: widget.clip.transitionDurationMs,
        outgoingVisibleMs: widget.clip.visibleDurationMs,
        incomingVisibleMs: nextClip.visibleDurationMs,
      );
      // Don't resume mid-clip on short split pieces (causes instant skip).
      if (window >= 80 && nextClip.visibleDurationMs > window * 2) {
        final nextSpeed = videoClipSpeedFactor(nextClip);
        if (nextClip.playsReversedBake) {
          final span = nextClip.trimmedSourceDurationMs;
          final resume = (window * nextSpeed)
              .round()
              .clamp(0, math.max(0, span - 1))
              .toInt();
          playback.setNextClipResumeSourceMs(resume);
        } else {
          final resume = (nextClip.trimStartMs + (window * nextSpeed).round())
              .clamp(nextClip.trimStartMs, nextClip.effectiveTrimEndMs - 1)
              .toInt();
          playback.setNextClipResumeSourceMs(resume);
        }
      } else {
        playback.setNextClipResumeSourceMs(null);
      }
    } else {
      // Soft visual blend only — never seek into the next clip by a fixed
      // window (short split pieces were jumping to the end and getting skipped).
      playback.setNextClipResumeSourceMs(null);
    }

    final warmed = _nextController;
    final canPromote = warmed != null &&
        warmed.value.isInitialized &&
        _nextBoundClipId == nextClip.id;

    _advancing = true;
    // Detach immediately so the ending reverse file cannot fire another advance.
    _controller?.removeListener(_onPlaybackTick);
    _boundClipId = null;

    if (canPromote) {
      unawaited(
        _promoteNextController(nextClip: nextClip, incoming: warmed),
      );
    }

    ref.read(selectedClipIndexProvider(widget.project.id).notifier).state =
        next;
    return _AdvanceOutcome.handedOff;
  }

  /// Moves the trim window onto [nextClip] without touching the decoder.
  ///
  /// Only valid when [clipsAreContinuous] holds, i.e. the player is already
  /// decoding exactly the frames [nextClip] wants next.
  void _adoptContinuousClip(VideoClip nextClip) {
    final controller = _controller;
    if (controller == null) return;

    _boundClipId = nextClip.id;
    _trimStartMs = nextClip.trimStartMs;
    _trimEndMs = nextClip.effectiveTrimEndMs;
    _advancing = false;
    _initError = null;

    final playback = ref.read(editorPlaybackProvider.notifier);
    playback.setNextClipResumeSourceMs(null);
    unawaited(
      playback.bind(
        controller: controller,
        trimStartMs: _trimStartMs,
        trimEndMs: _trimEndMs,
        clipId: nextClip.id,
        timelineStartMs: nextClip.timelineStartMs,
        playbackSpeed: videoClipSpeedFactor(nextClip),
      ),
    );
  }

  void _applyTrimBounds(({int startMs, int endMs}) trim) {
    _trimStartMs = trim.startMs;
    _trimEndMs = trim.endMs;
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (_boundClipId != widget.clip.id) return;
    final pos = controller.value.position.inMilliseconds;
    if (pos >= _trimEndMs) {
      final outcome = _tryAdvanceToNextClip();
      if (outcome == _AdvanceOutcome.continued) return;
      if (outcome == _AdvanceOutcome.handedOff) {
        unawaited(controller.pause());
        return;
      }
      unawaited(controller.seekTo(Duration(milliseconds: _trimStartMs)));
    } else if (pos < _trimStartMs) {
      unawaited(controller.seekTo(Duration(milliseconds: _trimStartMs)));
    }
    ref.read(editorPlaybackProvider.notifier).updateTrim(
          trimStartMs: _trimStartMs,
          trimEndMs: _trimEndMs,
        );
  }

  void _onPlaybackTick() {
    if (ref.read(editorPlaybackProvider).isScrubbing) return;
    if (_advancing) return;
    // Ignore ticks while widget already moved to the next clip but the old
    // reverse decoder is still attached.
    if (_boundClipId == null || _boundClipId != widget.clip.id) return;
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final positionMs = controller.value.position.inMilliseconds;
    final durationMs = controller.value.duration.inMilliseconds;
    final playing = controller.value.isPlaying ||
        ref.read(editorPlaybackProvider.notifier).sequencePlaying;

    // Prefer real file end for reverse bakes (span can be a few ms longer).
    final endMs = durationMs > 80
        ? math.min(_trimEndMs, durationMs)
        : _trimEndMs;
    // Require being truly near the end while still decoding this clip.
    // Do NOT treat "paused + sequencePlaying" as end — that skipped the next clip.
    final atClipEnd = endMs > 80 && positionMs >= endMs - 60;

    if (playing && atClipEnd) {
      final outcome = _tryAdvanceToNextClip();
      if (outcome == _AdvanceOutcome.continued) return;
      if (outcome == _AdvanceOutcome.handedOff) {
        unawaited(controller.pause());
        return;
      }
      unawaited(controller.pause());
      ref.read(editorPlaybackProvider.notifier).markSequenceStopped();
      return;
    }
    if (playing && positionMs < _trimStartMs) {
      unawaited(controller.seekTo(Duration(milliseconds: _trimStartMs)));
    }
    _syncCurvePlaybackSpeed(positionMs);
    _syncIncomingPreview(positionMs);
  }

  void _syncCurvePlaybackSpeed(int positionMs) {
    final clip = widget.clip;
    if (clip.speedCurve.isEmpty || clip.speedCurve == SpeedCurveId.none) {
      return;
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final span = clip.trimmedSourceDurationMs;
    if (span <= 0) return;
    final origin = clip.playsReversedBake ? 0 : clip.trimStartMs;
    final progress =
        ((positionMs - origin) / span).clamp(0.0, 1.0);
    final speed = videoClipInstantSpeed(clip, progress);
    if ((speed - _lastAppliedPlaybackSpeed).abs() < 0.04) return;
    _lastAppliedPlaybackSpeed = speed;
    unawaited(controller.setPlaybackSpeed(speed));
  }

  void _syncIncomingPreview(int positionMs) {
    final next = widget.nextClip;
    final incoming = _nextController;
    if (next == null ||
        incoming == null ||
        !incoming.value.isInitialized ||
        _nextBoundClipId != next.id) {
      return;
    }

    final hasExport = widget.clip.hasExportTransition;
    if (!hasExport &&
        (_trimEndMs < 500 || next.visibleDurationMs < 500)) {
      return;
    }

    final window = hasExport
        ? clampTransitionDurationMs(
            requestedMs: widget.clip.transitionDurationMs,
            outgoingVisibleMs: widget.clip.visibleDurationMs,
            incomingVisibleMs: next.visibleDurationMs,
          )
        : math.min(_kSoftCutMs, math.max(80, (_trimEndMs * 0.18).round()));
    if (window < 80) return;

    final start = hasExport
        ? clipTransitionSourceStartMs(clip: widget.clip, windowMs: window)
        : math.max(_trimStartMs, _trimEndMs - window);

    // Warm the next decoder early so the blend does not hitch.
    const warmupMs = 400;
    if (positionMs < start - warmupMs) {
      if (incoming.value.isPlaying) {
        unawaited(incoming.pause());
      }
      return;
    }
    final nextIn = next.playsReversedBake ? 0 : next.trimStartMs;
    if (positionMs < start) {
      if (_nextPrimedClipId != next.id) {
        _nextPrimedClipId = next.id;
        unawaited(incoming.seekTo(Duration(milliseconds: nextIn)));
      }
      if (incoming.value.isPlaying) {
        unawaited(incoming.pause());
      }
      return;
    }
    if (_nextPlayingClipId != next.id) {
      _nextPlayingClipId = next.id;
      if (_nextPrimedClipId != next.id) {
        _nextPrimedClipId = next.id;
        unawaited(incoming.seekTo(Duration(milliseconds: nextIn)));
      }
      unawaited(incoming.play());
    }
  }

  @override
  void dispose() {
    _controllerGen++;
    _nextControllerGen++;
    _boundClipId = null;
    final c = _controller;
    _controller?.removeListener(_onPlaybackTick);
    if (c != null) {
      // Provider may already be disposed with the route.
      try {
        ref.read(editorPlaybackProvider.notifier).unbind(c);
      } catch (_) {}
    }
    _controller?.dispose();
    _nextController?.dispose();
    _nextBoundClipId = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<LiveMixDraft?>(liveMixDraftProvider, (previous, next) {
      _scheduleOriginalVolume();
    });
    ref.watch(trimPreviewProvider(widget.clip.id));
    ref.watch(editorPlaybackProvider.select((s) => s.isScrubbing));
    ref.watch(editorPlaybackProvider.select((s) => s.scrubRevision));
    final selectedTextLayerId = ref.watch(selectedTextLayerIdProvider(widget.project.id));
    final selectedStickerLayerId = ref.watch(selectedStickerLayerIdProvider(widget.project.id));
    final selectedPipLayerId = ref.watch(selectedPipLayerIdProvider(widget.project.id));
    final liveStickerLayer = ref.watch(liveStickerTimelineLayerProvider);
    final liveTextLayer = ref.watch(liveTextLayerProvider);
    final playback = ref.watch(editorPlaybackProvider);
    final pendingEffect = ref.watch(pendingVisualEffectProvider);
    final draftClipFilter = ref.watch(draftClipFilterProvider);
    final filterState = draftClipFilter ?? widget.clip.filter;
    final look = filterState.toPreviewLook(
      filterPresetName: FilterCatalog.presetNameForId(filterState.filterId),
      visualEffect: pendingEffect ?? widget.project.look.visualEffect,
    );
    final effectId = pendingEffect ?? look.visualEffect;
    final trim = _effectiveTrim(widget.clip);
    // Reverse-bake bounds are synced to the real file duration in
    // [_initController]. Do not overwrite them with the nominal trim span
    // or playback freezes just before the next (split) clip.
    final bakeSynced = widget.clip.playsReversedBake &&
        _controller != null &&
        _controller!.value.isInitialized;
    if (!bakeSynced &&
        (_trimStartMs != trim.startMs || _trimEndMs != trim.endMs)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _applyTrimBounds(trim);
      });
    }

    final controller = _controller;

    final stack = Stack(
      alignment: Alignment.center,
      fit: StackFit.expand,
      children: [
        if (_initError != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _initError.toString(),
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          )
        else if (controller == null || !controller.value.isInitialized)
          Center(
            child: CircularProgressIndicator(
              color: context.editorHomeTheme.linkTextColor,
            ),
          )
        else
          ListenableBuilder(
            listenable: controller,
            builder: (context, _) => _TransitionPreview(
              controller: controller,
              nextController: _nextController,
              clip: widget.clip,
              nextClip: widget.nextClip,
              cropOverride: widget.cropOverride,
              ignoreClipCrop: widget.ignoreClipCrop,
              trimEndMs: _trimEndMs,
              softCutMs: _kSoftCutMs,
            ),
          ),
        _TextOverlay(
          project: widget.project,
          selectedTextLayerId: selectedTextLayerId,
          selectedStickerLayerId: selectedStickerLayerId,
          selectedPipLayerId: selectedPipLayerId,
          isPlaying: playback.isPlaying,
          liveStickerLayer: liveStickerLayer,
          liveTextLayer: liveTextLayer,
          playbackPositionMs: playback.playheadTimelineMs > 0
              ? playback.playheadTimelineMs
              : videoSourceToTimelineMs(
                  clip: widget.clip,
                  sourceMs: playback.position.inMilliseconds,
                ),
        ),
      ],
    );

    return _LookPreview(
      look: look,
      effectId: effectId,
      child: stack,
    );
  }
}

class _TransitionPreview extends StatefulWidget {
  const _TransitionPreview({
    required this.controller,
    required this.nextController,
    required this.clip,
    required this.nextClip,
    required this.trimEndMs,
    this.softCutMs = 280,
    this.cropOverride,
    this.ignoreClipCrop = false,
  });

  final VideoPlayerController controller;
  final VideoPlayerController? nextController;
  final VideoClip clip;
  final VideoClip? nextClip;
  final int trimEndMs;
  final int softCutMs;
  final CropDraft? cropOverride;
  final bool ignoreClipCrop;

  @override
  State<_TransitionPreview> createState() => _TransitionPreviewState();
}

class _TransitionPreviewState extends State<_TransitionPreview>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _smoothT = 0;
  double _targetT = 0;
  Duration _lastTick = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    final dtMs = (_lastTick == Duration.zero)
        ? 16.0
        : (elapsed - _lastTick).inMicroseconds / 1000.0;
    _lastTick = elapsed;
    // Follow video progress with a soft ease so frame jumps feel continuous.
    final alpha = (1 - math.exp(-dtMs / 70)).clamp(0.06, 0.38);
    final next = _smoothT + (_targetT - _smoothT) * alpha;
    if ((next - _smoothT).abs() < 0.0008 &&
        (next - _targetT).abs() < 0.002) {
      if (_smoothT != _targetT) {
        setState(() => _smoothT = _targetT);
      }
      return;
    }
    setState(() => _smoothT = next);
  }

  double _rawProgress() {
    final next = widget.nextClip;
    if (next == null) return 0;
    final hasExport = widget.clip.hasExportTransition;
    // Short split pieces: no soft blend (avoids jump/skip).
    if (!hasExport &&
        (widget.trimEndMs < 500 || next.visibleDurationMs < 500)) {
      return 0;
    }
    final window = hasExport
        ? clampTransitionDurationMs(
            requestedMs: widget.clip.transitionDurationMs,
            outgoingVisibleMs: widget.clip.visibleDurationMs,
            incomingVisibleMs: next.visibleDurationMs,
          )
        : math.min(
            widget.softCutMs,
            math.max(80, (widget.trimEndMs * 0.18).round()),
          );
    if (window < 80) return 0;
    final pos = widget.controller.value.position.inMilliseconds;
    final start = hasExport
        ? clipTransitionSourceStartMs(clip: widget.clip, windowMs: window)
        : math.max(0, widget.trimEndMs - window);
    final span = (widget.trimEndMs - start).clamp(1, 1 << 30);
    if (pos < start) return 0;
    return ((pos - start) / span).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    _targetT = _rawProgress();
    final current = _CroppedPlayer(
      controller: widget.controller,
      clip: widget.clip,
      cropOverride: widget.cropOverride,
      ignoreClipCrop: widget.ignoreClipCrop,
    );
    final next = widget.nextClip;
    final incoming = widget.nextController;
    if (next == null ||
        incoming == null ||
        !incoming.value.isInitialized ||
        _smoothT <= 0.001) {
      return current;
    }

    final t = Curves.easeInOutCubic.transform(_smoothT.clamp(0.0, 1.0));
    final type = widget.clip.hasExportTransition
        ? widget.clip.transitionType
        : ClipTransitionType.dissolve;

    final incomingPlayer = _CroppedPlayer(
      controller: incoming,
      clip: next,
      ignoreClipCrop: widget.ignoreClipCrop,
    );

    if (type == ClipTransitionType.fadeToBlack ||
        type == ClipTransitionType.fadeToWhite) {
      final color = type == ClipTransitionType.fadeToWhite
          ? Colors.white
          : Colors.black;
      // Soft dip: outgoing fades out through color, then incoming fades in.
      final outOpacity = (1 - Curves.easeIn.transform(t)).clamp(0.0, 1.0);
      final inOpacity = Curves.easeOut.transform(t).clamp(0.0, 1.0);
      final dip = (math.sin(t * math.pi)).clamp(0.0, 1.0);
      return Stack(
        fit: StackFit.expand,
        children: [
          Opacity(opacity: outOpacity, child: current),
          Opacity(opacity: inOpacity, child: incomingPlayer),
          ColoredBox(color: color.withValues(alpha: dip * 0.92)),
        ],
      );
    }

    if (type == ClipTransitionType.wipe) {
      return LayoutBuilder(
        builder: (context, constraints) {
          return Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.hardEdge,
            children: [
              current,
              ClipRect(
                clipper: _WipeRevealClipper(t),
                child: incomingPlayer,
              ),
            ],
          );
        },
      );
    }

    if (type == ClipTransitionType.slide || type == ClipTransitionType.push) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final dx = constraints.maxWidth * t;
          final pushOutgoing = type == ClipTransitionType.push;
          return Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.hardEdge,
            children: [
              Transform.translate(
                offset: Offset(pushOutgoing ? -dx : 0, 0),
                filterQuality: FilterQuality.medium,
                child: current,
              ),
              Transform.translate(
                offset: Offset(constraints.maxWidth - dx, 0),
                filterQuality: FilterQuality.medium,
                child: incomingPlayer,
              ),
            ],
          );
        },
      );
    }

    // Dissolve — true crossfade with eased opacities.
    return Stack(
      fit: StackFit.expand,
      children: [
        Opacity(opacity: 1 - t, child: current),
        Opacity(opacity: t, child: incomingPlayer),
      ],
    );
  }
}

class _WipeRevealClipper extends CustomClipper<Rect> {
  _WipeRevealClipper(this.progress);

  final double progress;

  @override
  Rect getClip(Size size) {
    return Rect.fromLTWH(0, 0, size.width * progress.clamp(0.0, 1.0), size.height);
  }

  @override
  bool shouldReclip(covariant _WipeRevealClipper oldClipper) =>
      oldClipper.progress != progress;
}

class _CroppedPlayer extends StatelessWidget {
  const _CroppedPlayer({
    required this.controller,
    required this.clip,
    this.cropOverride,
    this.ignoreClipCrop = false,
  });

  final VideoPlayerController controller;
  final VideoClip clip;
  final CropDraft? cropOverride;
  final bool ignoreClipCrop;

  @override
  Widget build(BuildContext context) {
    final size = controller.value.size;
    final video = SizedBox(
      width: size.width,
      height: size.height,
      child: RepaintBoundary(child: VideoPlayer(controller)),
    );

    // Canvas mode: sharp contain only — frame handles scale/pan.
    if (ignoreClipCrop && cropOverride == null) {
      return FittedBox(
        fit: BoxFit.contain,
        clipBehavior: Clip.hardEdge,
        child: video,
      );
    }

    final zoom = cropOverride?.previewZoom ?? clip.cropPreviewZoom;
    final ox = cropOverride?.offsetX ?? clip.cropOffsetX;
    final oy = cropOverride?.offsetY ?? clip.cropOffsetY;
    final aspect = cropOverride?.aspect.aspectRatio;

    // Contain keeps native pixels sharp; high filterQuality for zoom/pan.
    Widget framed = FittedBox(
      fit: aspect == null ? BoxFit.contain : BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: Transform.translate(
        offset: Offset(ox * 40, oy * 40),
        filterQuality: FilterQuality.high,
        child: Transform.scale(
          scale: zoom,
          filterQuality: FilterQuality.high,
          child: video,
        ),
      ),
    );

    if (aspect != null) {
      framed = Center(
        child: AspectRatio(aspectRatio: aspect, child: framed),
      );
    }

    // Match export order: hflip, then clockwise rotate.
    if (clip.flipHorizontal) {
      framed = Transform.flip(flipX: true, child: framed);
    }

    final rotationDeg =
        clip.rotation + (cropOverride?.rotationDegrees ?? 0);
    if (rotationDeg % 360 != 0) {
      framed = Transform.rotate(
        angle: rotationDeg * math.pi / 180.0,
        filterQuality: FilterQuality.high,
        child: framed,
      );
    }

    return ClipRect(child: framed);
  }
}

class _LookPreview extends StatefulWidget {
  const _LookPreview({
    required this.look,
    required this.effectId,
    required this.child,
  });

  final PreviewLook look;
  final String? effectId;
  final Widget child;

  @override
  State<_LookPreview> createState() => _LookPreviewState();
}

class _LookPreviewState extends State<_LookPreview>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  static bool _isAnimatedEffect(String? id) {
    return switch (id) {
      'shake' ||
      'vibrate' ||
      'tremble' ||
      'thrill' ||
      'bounce' ||
      'flash' ||
      'noise' ||
      'grain' ||
      'zoom' ||
      'slow_zoom' ||
      'jump_zoom' ||
      'zoom_out' ||
      'beat_zoom' ||
      'rgb' ||
      'glitch' ||
      'distortion' ||
      'warp' ||
      'scan' ||
      'light' ||
      'flare' ||
      'sparkle' ||
      'confetti' ||
      'fade_in' ||
      'fade_out' ||
      'fade_blink' ||
      'motion_blur' ||
      'radial_blur' =>
        true,
      _ => false,
    };
  }

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
    _syncPulse();
  }

  @override
  void didUpdateWidget(covariant _LookPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.effectId != widget.effectId) {
      _syncPulse();
    }
  }

  void _syncPulse() {
    if (_isAnimatedEffect(widget.effectId)) {
      if (!_pulse.isAnimating) {
        _pulse.repeat(reverse: true);
      }
    } else {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final look = widget.look;
    final effectId = widget.effectId;
    final vig = look.vignette.clamp(0.0, 1.0);
    final gradeLook = vig > 0.01 ? look.copyWith(vignette: 0) : look;

    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final t = _pulse.value;
        Widget framed = ColorFiltered(
          colorFilter: ColorFilter.matrix(gradeLook.colorMatrix()),
          child: widget.child,
        );
        if (vig > 0.01) {
          framed = Stack(
            fit: StackFit.passthrough,
            children: [
              framed,
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment.center,
                        radius: 1.05,
                        colors: [
                          Colors.transparent,
                          Colors.black.withValues(alpha: vig * 0.72),
                        ],
                        stops: const [0.4, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        }

        framed = _applyVisualEffect(framed, effectId, t);
        return framed;
      },
    );
  }

  Widget _applyVisualEffect(Widget framed, String? effectId, double t) {
    switch (effectId) {
      case 'blur':
      case 'glass':
      case 'soft_blur':
        final sigma = effectId == 'soft_blur' ? 1.4 : 2.4;
        return ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
          child: framed,
        );
      case 'motion_blur':
        return ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 3.2 + 2 * t, sigmaY: 0.4),
          child: framed,
        );
      case 'radial_blur':
        return ClipRect(
          child: Transform.scale(
            scale: 1.0 + 0.06 * t,
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 1.8, sigmaY: 1.8),
              child: framed,
            ),
          ),
        );
      case 'glitch':
      case 'rgb':
        final shift = 1.5 + 3.5 * t;
        return Transform.translate(
          offset: Offset(math.sin(t * math.pi * 2) * shift * 0.25, 0),
          child: ColorFiltered(
            colorFilter: ColorFilter.matrix(<double>[
              1.2 + 0.15 * t, 0, 0.12 + 0.08 * t, 0, 0,
              0, 1.0, 0, 0, 0,
              0.08 + 0.06 * t, 0, 1.22 + 0.1 * t, 0, 0,
              0, 0, 0, 1, 0,
            ]),
            child: framed,
          ),
        );
      case 'sepia':
      case 'vhs':
      case 'vintage':
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            0.39, 0.77, 0.19, 0, 0,
            0.35, 0.69, 0.17, 0, 0,
            0.27, 0.53, 0.13, 0, 0,
            0, 0, 0, 1, 0,
          ]),
          child: framed,
        );
      case 'cinema':
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            1.05, 0, 0, 0, -8,
            0, 1.0, 0, 0, -6,
            0, 0, 1.15, 0, 4,
            0, 0, 0, 1, 0,
          ]),
          child: framed,
        );
      case 'shake':
      case 'vibrate':
      case 'tremble':
      case 'thrill':
        final amp = switch (effectId) {
          'vibrate' => 2.5,
          'tremble' => 3.5,
          'thrill' => 7.0,
          _ => 5.0,
        };
        final freq = effectId == 'thrill' ? 4.0 : 2.0;
        return Transform.translate(
          offset: Offset(
            math.sin(t * math.pi * freq) * amp,
            math.cos(t * math.pi * freq) * amp * 0.6,
          ),
          child: framed,
        );
      case 'bounce':
        return Transform.translate(
          offset: Offset(0, -math.sin(t * math.pi * 2).abs() * 8),
          child: framed,
        );
      case 'flash':
        return Stack(
          fit: StackFit.passthrough,
          children: [
            ColorFiltered(
              colorFilter: ColorFilter.matrix(<double>[
                1 + 0.2 * t, 0, 0, 0, 20 * t,
                0, 1 + 0.2 * t, 0, 0, 20 * t,
                0, 0, 1 + 0.2 * t, 0, 20 * t,
                0, 0, 0, 1, 0,
              ]),
              child: framed,
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Colors.white.withValues(alpha: 0.08 + 0.35 * t),
                ),
              ),
            ),
          ],
        );
      case 'noise':
      case 'grain':
        return Stack(
          fit: StackFit.passthrough,
          children: [
            framed,
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _FilmGrainPainter(seed: t),
                ),
              ),
            ),
          ],
        );
      case 'zoom':
      case 'slow_zoom':
        final scale = effectId == 'slow_zoom'
            ? 1.0 + 0.08 * t
            : 1.0 + 0.12 * t;
        return ClipRect(
          child: Transform.scale(
            scale: scale,
            child: framed,
          ),
        );
      case 'jump_zoom':
      case 'beat_zoom':
        final pulse = (math.sin(t * math.pi * 4).abs());
        return ClipRect(
          child: Transform.scale(
            scale: 1.0 + 0.18 * pulse,
            child: framed,
          ),
        );
      case 'zoom_out':
        final scale = 1.18 - 0.12 * t;
        return ClipRect(
          child: Transform.scale(
            scale: scale,
            child: framed,
          ),
        );
      case 'fade_in':
        return Opacity(
          opacity: (0.15 + 0.85 * t).clamp(0.0, 1.0),
          child: framed,
        );
      case 'fade_out':
        return Opacity(
          opacity: (1.0 - 0.85 * t).clamp(0.0, 1.0),
          child: framed,
        );
      case 'fade_blink':
        final blink = (math.sin(t * math.pi * 6) + 1) / 2;
        return Opacity(
          opacity: 0.35 + 0.65 * blink,
          child: framed,
        );
      case 'distortion':
      case 'warp':
        final skew = 0.04 * (t - 0.5);
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(0, 1, skew)
            ..setEntry(1, 0, -skew * 0.6)
            ..scale(1.0 + 0.04 * t),
          child: ColorFiltered(
            colorFilter: ColorFilter.matrix(<double>[
              1.05 + 0.05 * t, 0.04, -0.04, 0, 0,
              -0.02, 1.0, 0.04, 0, 0,
              0.03, -0.03, 1.04 + 0.04 * t, 0, 0,
              0, 0, 0, 1, 0,
            ]),
            child: framed,
          ),
        );
      case 'light':
      case 'flare':
        return Stack(
          fit: StackFit.passthrough,
          children: [
            ColorFiltered(
              colorFilter: ColorFilter.matrix(<double>[
                1.1 + 0.08 * t, 0.04, 0, 0, 8,
                0.02, 1.06 + 0.05 * t, 0.02, 0, 6,
                0, 0.02, 0.96, 0, 2,
                0, 0, 0, 1, 0,
              ]),
              child: framed,
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(-0.35 + 0.2 * t, -0.45),
                      radius: 0.85,
                      colors: [
                        Colors.white.withValues(alpha: 0.35 + 0.2 * t),
                        const Color(0xFFFFF3C4).withValues(alpha: 0.12),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.35, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      case 'vivid':
      case 'pop':
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            1.25, -0.1, -0.05, 0, 0,
            -0.05, 1.2, -0.05, 0, 0,
            -0.05, -0.1, 1.25, 0, 0,
            0, 0, 0, 1, 0,
          ]),
          child: framed,
        );
      case 'scan':
        return Stack(
          fit: StackFit.passthrough,
          children: [
            framed,
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _ScanlinePainter(offset: t),
                ),
              ),
            ),
          ],
        );
      case 'mirror':
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.diagonal3Values(-1.0, 1.0, 1.0),
          child: framed,
        );
      case 'sparkle':
      case 'confetti':
        return Stack(
          fit: StackFit.passthrough,
          children: [
            ColorFiltered(
              colorFilter: ColorFilter.matrix(<double>[
                1.1, 0, 0, 0, 10 * t,
                0, 1.1, 0, 0, 10 * t,
                0, 0, 1.15, 0, 8 * t,
                0, 0, 0, 1, 0,
              ]),
              child: framed,
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        Colors.white.withValues(alpha: 0.15 * t),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      case 'net':
        return Stack(
          fit: StackFit.passthrough,
          children: [
            framed,
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _MeshPainter()),
              ),
            ),
          ],
        );
      case 'polaroid':
        return ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            1.1, 0.05, 0, 0, 12,
            0.02, 1.05, 0.02, 0, 8,
            0, 0.02, 0.92, 0, 4,
            0, 0, 0, 1, 0,
          ]),
          child: framed,
        );
      default:
        return framed;
    }
  }
}

class _FilmGrainPainter extends CustomPainter {
  _FilmGrainPainter({required this.seed});

  final double seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random((seed * 9973).floor());
    final paint = Paint()..style = PaintingStyle.fill;
    final count = (size.width * size.height / 900).clamp(120, 480).toInt();
    for (var i = 0; i < count; i++) {
      final bright = rng.nextBool();
      paint.color = (bright ? Colors.white : Colors.black)
          .withValues(alpha: 0.04 + rng.nextDouble() * 0.1);
      final x = rng.nextDouble() * size.width;
      final y = rng.nextDouble() * size.height;
      canvas.drawRect(Rect.fromLTWH(x, y, 1.4, 1.4), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _FilmGrainPainter oldDelegate) =>
      oldDelegate.seed != seed;
}

class _ScanlinePainter extends CustomPainter {
  _ScanlinePainter({required this.offset});

  final double offset;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black.withValues(alpha: 0.18)
      ..strokeWidth = 1;
    final step = 3.0;
    final dy = offset * step;
    for (var y = -step + dy; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ScanlinePainter oldDelegate) =>
      oldDelegate.offset != offset;
}

class _MeshPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.08)
      ..strokeWidth = 1;
    const step = 12.0;
    for (var x = 0.0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = 0.0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TextOverlay extends ConsumerWidget {
  const _TextOverlay({
    required this.project,
    required this.selectedTextLayerId,
    required this.selectedStickerLayerId,
    required this.selectedPipLayerId,
    required this.playbackPositionMs,
    this.isPlaying = false,
    this.liveStickerLayer,
    this.liveTextLayer,
  });

  final EditorProject project;
  final String? selectedTextLayerId;
  final String? selectedStickerLayerId;
  final String? selectedPipLayerId;
  final int playbackPositionMs;
  final bool isPlaying;
  final StickerLayer? liveStickerLayer;
  final TextLayer? liveTextLayer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
        if (canvasSize.width <= 0 || canvasSize.height <= 0) {
          return const SizedBox.shrink();
        }

        final textById = {
          for (final layer in project.textLayers) layer.id: layer,
        };
        final stickerById = {
          for (final layer in project.stickerLayers) layer.id: layer,
        };
        final pipById = {
          for (final layer in project.pipLayers) layer.id: layer,
        };
        final children = <Widget>[];
        final animationDemo = ref.watch(textAnimationDemoProvider);
        for (final id in project.resolvedOverlayStack) {
          final text = textById[id];
          if (text != null) {
            final display =
                liveTextLayer?.id == text.id ? liveTextLayer! : text;
            final layerStart = display.timelineStartMs + display.trimStartMs;
            final layerEnd =
                display.timelineStartMs + display.effectiveTrimEndMs;
            final demoActive = animationDemo?.layerId == display.id;
            if (!demoActive &&
                (playbackPositionMs < layerStart ||
                    playbackPositionMs >= layerEnd)) {
              continue;
            }
            children.add(
              _TransformableTextLayer(
                key: ValueKey('overlay-text-$id'),
                layer: display,
                canvasSize: canvasSize,
                isSelected: selectedTextLayerId == text.id,
                onTap: () {
                  ref
                      .read(selectedAudioTrackIdProvider(project.id).notifier)
                      .state = null;
                  ref
                      .read(selectedOriginalAudioProvider(project.id).notifier)
                      .state = false;
                  ref.read(audioLanesExpandedProvider.notifier).state = false;
                  ref
                      .read(selectedTextLayerIdProvider(project.id).notifier)
                      .state = text.id;
                  ref.read(selectedEditorToolProvider.notifier).state =
                      EditorTool.text;
                },
                onUpdateLayer: (updatedLayer) {
                  final live = ref.read(liveTextLayerProvider);
                  if (live != null && live.id != updatedLayer.id) {
                    unawaited(
                      ref
                          .read(editorActionProvider.notifier)
                          .updateTextLayerComplete(
                            projectId: project.id,
                            layer: live,
                          ),
                    );
                  }
                  ref.read(liveTextLayerProvider.notifier).state =
                      updatedLayer;
                  unawaited(
                    ref
                        .read(editorActionProvider.notifier)
                        .updateTextLayerComplete(
                          projectId: project.id,
                          layer: updatedLayer,
                        ),
                  );
                },
                playbackPositionMs: playbackPositionMs,
              ),
            );
            continue;
          }
          final sticker = stickerById[id];
          if (sticker != null) {
            final display = liveStickerLayer?.id == sticker.id
                ? liveStickerLayer!
                : sticker;
            final stickerDemo = ref.watch(stickerAnimationDemoProvider);
            final demoActive = stickerDemo?.layerId == display.id;
            if (!demoActive &&
                !stickerVisibleAtTimeline(
                  layer: display,
                  timelineMs: playbackPositionMs,
                )) {
              continue;
            }
            children.add(
              _TransformableStickerLayer(
                key: ValueKey('overlay-sticker-$id'),
                layer: display,
                canvasSize: canvasSize,
                isSelected: selectedStickerLayerId == sticker.id,
                onTap: () {
                  ref
                      .read(selectedAudioTrackIdProvider(project.id).notifier)
                      .state = null;
                  ref
                      .read(selectedOriginalAudioProvider(project.id).notifier)
                      .state = false;
                  ref.read(audioLanesExpandedProvider.notifier).state = false;
                  ref
                      .read(selectedTextLayerIdProvider(project.id).notifier)
                      .state = null;
                  ref
                      .read(selectedPipLayerIdProvider(project.id).notifier)
                      .state = null;
                  ref
                      .read(
                        selectedStickerLayerIdProvider(project.id).notifier,
                      )
                      .state = sticker.id;
                  ref.read(selectedEditorToolProvider.notifier).state =
                      EditorTool.sticker;
                },
                onUpdateLayer: (updatedLayer) {
                  ref.read(editorActionProvider.notifier).updateStickerLayer(
                        projectId: project.id,
                        layer: updatedLayer,
                      );
                },
                playbackPositionMs: playbackPositionMs,
              ),
            );
            continue;
          }
          final pip = pipById[id];
          if (pip != null) {
            if (!pipVisibleAtTimeline(
              layer: pip,
              timelineMs: playbackPositionMs,
            )) {
              continue;
            }
            children.add(
              _TransformablePipLayer(
                key: ValueKey('overlay-pip-$id'),
                layer: pip,
                canvasSize: canvasSize,
                isSelected: selectedPipLayerId == pip.id,
                playbackPositionMs: playbackPositionMs,
                isPlaying: isPlaying,
                onTap: () {
                  ref
                      .read(selectedPipLayerIdProvider(project.id).notifier)
                      .state = pip.id;
                  ref.read(selectedEditorToolProvider.notifier).state =
                      EditorTool.pip;
                },
                onUpdateLayer: (updated) {
                  ref.read(editorActionProvider.notifier).updatePipLayer(
                        projectId: project.id,
                        layer: updated,
                      );
                },
              ),
            );
          }
        }

        if (children.isEmpty) return const SizedBox.shrink();

        return Stack(
          fit: StackFit.expand,
          children: children,
        );
      },
    );
  }
}

class _TransformableStickerLayer extends ConsumerStatefulWidget {
  const _TransformableStickerLayer({
    super.key,
    required this.layer,
    required this.canvasSize,
    required this.isSelected,
    required this.onTap,
    required this.onUpdateLayer,
    required this.playbackPositionMs,
  });

  final StickerLayer layer;
  final Size canvasSize;
  final bool isSelected;
  final VoidCallback onTap;
  final ValueChanged<StickerLayer> onUpdateLayer;
  final int playbackPositionMs;

  @override
  ConsumerState<_TransformableStickerLayer> createState() => _TransformableStickerLayerState();
}

class _TransformableStickerLayerState
    extends ConsumerState<_TransformableStickerLayer>
    with TickerProviderStateMixin {
  double _initialScale = 1.0;
  double _initialRotation = 0.0;
  Offset _initialPosition = Offset.zero;
  Offset _startDragPosition = Offset.zero;
  sticker_model.Sticker? _sticker;
  StickerLayer? _dragLayer;
  late AnimationController _loopAnimationController;
  late Animation<double> _loopAnimation;
  late AnimationController _demoController;
  String? _demoKey;

  @override
  void initState() {
    super.initState();
    _loopAnimationController = AnimationController(
      duration: Duration(milliseconds: widget.layer.loopAnimationDurationMs),
      vsync: this,
    );
    _loopAnimation = CurvedAnimation(
      parent: _loopAnimationController,
      curve: Curves.easeInOut,
    );
    _demoController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );
    _syncLoopController(forceRestart: true);
    _loadSticker();
  }

  Future<void> _loadSticker() async {
    final result =
        await ref.read(stickerRepositoryProvider).getStickerById(widget.layer.stickerId);
    if (!mounted) return;
    setState(() {
      switch (result) {
        case Success(data: final sticker):
          _sticker = sticker;
        case Failure():
          _sticker = null;
      }
    });
  }

  void _syncLoopController({bool forceRestart = false}) {
    final duration = Duration(
      milliseconds: widget.layer.loopAnimationDurationMs.clamp(100, 5000),
    );
    if (_loopAnimationController.duration != duration) {
      _loopAnimationController.duration = duration;
    }
    if (widget.layer.loopAnimation != 'none') {
      final reverse = widget.layer.loopAnimation == 'pulse' ||
          widget.layer.loopAnimation == 'bounce';
      if (!_loopAnimationController.isAnimating) {
        _loopAnimationController.repeat(reverse: reverse);
      } else if (forceRestart) {
        _loopAnimationController
          ..stop()
          ..reset()
          ..repeat(reverse: reverse);
      }
    } else {
      _loopAnimationController.stop();
      _loopAnimationController.reset();
    }
  }

  void _syncDemoController(LayerAnimationDemo? demo) {
    if (demo == null || demo.layerId != widget.layer.id) {
      if (_demoKey != null) {
        _demoKey = null;
        _demoController.stop();
        _demoController.reset();
      }
      return;
    }
    final key =
        '${demo.layerId}|${demo.phase}|${demo.startedAtMs}|${demo.durationMs}';
    if (key == _demoKey) return;
    _demoKey = key;
    _demoController.duration = Duration(
      milliseconds: demo.durationMs.clamp(120, 5000),
    );
    _demoController
      ..stop()
      ..reset();
    if (demo.phase == 'loop') {
      final reverse = widget.layer.loopAnimation == 'pulse' ||
          widget.layer.loopAnimation == 'bounce';
      _demoController.repeat(reverse: reverse);
    } else {
      unawaited(_demoController.forward());
    }
  }

  double _getInAnimationProgress(LayerAnimationDemo? demo) {
    if (demo != null) {
      if (demo.phase == 'in') return _demoController.value.clamp(0.0, 1.0);
      if (demo.phase == 'out' || demo.phase == 'loop') return 1.0;
    }
    if (widget.layer.inAnimation == 'none') return 1.0;
    final layerStart = widget.layer.timelineStartMs;
    final progress = (widget.playbackPositionMs - layerStart) /
        widget.layer.inAnimationDurationMs;
    if (progress < 0) return 0.0;
    if (progress > 1) return 1.0;
    return progress.clamp(0.0, 1.0);
  }

  double _getOutAnimationProgress(LayerAnimationDemo? demo) {
    if (demo != null) {
      if (demo.phase == 'out') return _demoController.value.clamp(0.0, 1.0);
      return 0.0;
    }
    if (widget.layer.outAnimation == 'none') return 0.0;
    final layerEnd = widget.layer.timelineEndMs;
    final animationStart = layerEnd - widget.layer.outAnimationDurationMs;
    final progress = (widget.playbackPositionMs - animationStart) /
        widget.layer.outAnimationDurationMs;
    if (progress < 0) return 0.0;
    if (progress > 1) return 1.0;
    return progress.clamp(0.0, 1.0);
  }

  double _getLoopAnimationValue(LayerAnimationDemo? demo) {
    if (demo != null) {
      if (demo.phase == 'loop') return _demoController.value;
      return 0.0;
    }
    if (widget.layer.loopAnimation == 'none') return 0.0;
    return _loopAnimation.value;
  }

  double _easeOutCubic(double t) => 1 - (1 - t) * (1 - t) * (1 - t);

  double _easeInCubic(double t) => t * t * t;

  double _easeInOutCubic(double t) =>
      t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;

  @override
  void didUpdateWidget(covariant _TransformableStickerLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragLayer != null &&
        (widget.layer.x != oldWidget.layer.x ||
            widget.layer.y != oldWidget.layer.y ||
            widget.layer.scale != oldWidget.layer.scale ||
            widget.layer.rotation != oldWidget.layer.rotation)) {
      _dragLayer = null;
    }
    if (oldWidget.layer.stickerId != widget.layer.stickerId) {
      _loadSticker();
    }
    if (oldWidget.layer.loopAnimation != widget.layer.loopAnimation ||
        oldWidget.layer.loopAnimationDurationMs !=
            widget.layer.loopAnimationDurationMs) {
      _syncLoopController(forceRestart: true);
    }
  }

  @override
  void dispose() {
    _loopAnimationController.dispose();
    _demoController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final demo = ref.read(stickerAnimationDemoProvider);
    _syncDemoController(
      (demo != null && demo.layerId == widget.layer.id) ? demo : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final layer = _dragLayer ?? widget.layer;
    final halfW = widget.canvasSize.width / 2;
    final halfH = widget.canvasSize.height / 2;
    final demo = ref.watch(stickerAnimationDemoProvider);
    final activeDemo =
        (demo != null && demo.layerId == widget.layer.id) ? demo : null;

    ref.listen<LayerAnimationDemo?>(stickerAnimationDemoProvider, (prev, next) {
      _syncDemoController(
        (next != null && next.layerId == widget.layer.id) ? next : null,
      );
    });

    return AnimatedBuilder(
      animation: Listenable.merge([_loopAnimationController, _demoController]),
      builder: (context, _) {
        final inProgress = _easeOutCubic(_getInAnimationProgress(activeDemo));
        final outProgress = _easeInCubic(_getOutAnimationProgress(activeDemo));
        final loopValue = _getLoopAnimationValue(activeDemo);

        var animatedOpacity = layer.opacity;
        var animatedScale = layer.scale;
        var animatedOffset = Offset.zero;

        switch (layer.inAnimation) {
          case 'fade':
            animatedOpacity = layer.opacity * inProgress;
          case 'slideUp':
            animatedOffset = Offset(0, (1 - inProgress) * 100);
            animatedOpacity = layer.opacity * inProgress;
          case 'slideDown':
            animatedOffset = Offset(0, (1 - inProgress) * -100);
            animatedOpacity = layer.opacity * inProgress;
          case 'slideLeft':
            animatedOffset = Offset((1 - inProgress) * 100, 0);
            animatedOpacity = layer.opacity * inProgress;
          case 'slideRight':
            animatedOffset = Offset((1 - inProgress) * -100, 0);
            animatedOpacity = layer.opacity * inProgress;
          case 'zoom':
            animatedScale = layer.scale * (0.15 + 0.85 * inProgress);
            animatedOpacity = layer.opacity * inProgress;
          case 'pop':
            final popProgress = _easeOutCubic(inProgress);
            animatedScale = layer.scale * (0.5 + 0.5 * popProgress);
            animatedOpacity = layer.opacity * popProgress;
          case 'none':
          default:
            break;
        }

        switch (layer.outAnimation) {
          case 'fade':
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'slideUp':
            animatedOffset = animatedOffset + Offset(0, outProgress * -100);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'slideDown':
            animatedOffset = animatedOffset + Offset(0, outProgress * 100);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'slideLeft':
            animatedOffset = animatedOffset + Offset(outProgress * -100, 0);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'slideRight':
            animatedOffset = animatedOffset + Offset(outProgress * 100, 0);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'zoom':
            animatedScale = animatedScale * (1 - outProgress * 0.85);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'none':
          default:
            break;
        }

        switch (layer.loopAnimation) {
          case 'pulse':
            final pulseValue = 0.88 + 0.12 * _easeInOutCubic(loopValue);
            animatedScale = animatedScale * pulseValue;
          case 'bounce':
            final bounceValue = (1 - _easeInOutCubic(loopValue)) * -12;
            animatedOffset = animatedOffset + Offset(0, bounceValue);
          case 'shake':
            final shakeValue = math.sin(loopValue * math.pi * 2) * 8;
            animatedOffset = animatedOffset + Offset(shakeValue, 0);
          case 'none':
          default:
            break;
        }

        return Align(
          alignment:
              Alignment(layer.x.clamp(-1.0, 1.0), layer.y.clamp(-1.0, 1.0)),
          child: Transform.translate(
            offset: animatedOffset,
            child: Transform.rotate(
              angle: layer.rotation * math.pi / 180,
              child: Transform.scale(
                scale: animatedScale,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.onTap,
                  onScaleStart: (details) {
                    widget.onTap();
                    setState(() {
                      _dragLayer = layer;
                      _initialPosition = Offset(layer.x, layer.y);
                      _startDragPosition = details.focalPoint;
                      _initialScale = layer.scale;
                      _initialRotation = layer.rotation.toDouble();
                    });
                  },
                  onScaleUpdate: (details) {
                    if (_dragLayer == null) return;
                    final delta = details.focalPoint - _startDragPosition;
                    final next = widget.layer.copyWith(
                      x: (_initialPosition.dx + delta.dx / halfW)
                          .clamp(-1.0, 1.0),
                      y: (_initialPosition.dy + delta.dy / halfH)
                          .clamp(-1.0, 1.0),
                      scale: (_initialScale * details.scale).clamp(0.1, 5.0),
                      rotation: (_initialRotation +
                              details.rotation * (180 / math.pi))
                          .round(),
                    );
                    setState(() => _dragLayer = next);
                  },
                  onScaleEnd: (_) {
                    final live = _dragLayer;
                    setState(() {
                      _dragLayer = null;
                      _initialPosition = Offset.zero;
                      _startDragPosition = Offset.zero;
                      _initialScale = 1.0;
                      _initialRotation = 0.0;
                    });
                    if (live != null) widget.onUpdateLayer(live);
                  },
                  child: SizedBox(
                    width: 88,
                    height: 88,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        StickerBlendLayer(
                          blendMode: layer.blendMode,
                          child: Opacity(
                            opacity: animatedOpacity.clamp(0.0, 1.0),
                            child: Center(
                              child: _buildStickerContent(home, layer),
                            ),
                          ),
                        ),
                        if (widget.isSelected)
                          Positioned.fill(
                            child: IgnorePointer(
                              child: Container(
                                decoration: BoxDecoration(
                                  border: Border.all(
                                    color: home.linkTextColor,
                                    width: 2,
                                  ),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildStickerContent(EditorHomeTheme home, StickerLayer layer) {
    if (layer.isEmoji) {
      return Text(
        layer.glyph!,
        style: const TextStyle(fontSize: 48),
      );
    }

    if (layer.isGif) {
      final localMs =
          (widget.playbackPositionMs - layer.timelineStartMs).clamp(0, 1 << 30);
      return PlayheadSyncedGif(
        source: layer.sourcePath!,
        localTimelineMs: localMs,
        size: 72,
      );
    }

    final imagePath = layer.sourcePath ??
        (_sticker != null ? _sticker!.source : null);
    if (imagePath != null && imagePath.isNotEmpty) {
      final path = imagePath.trim();
      if (path.startsWith('http://') || path.startsWith('https://')) {
        return Image.network(
          path,
          width: 72,
          height: 72,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => Icon(
            Icons.broken_image_rounded,
            color: home.linkTextColor,
            size: 40,
          ),
        );
      }
      if (path.startsWith('assets/')) {
        return Image.asset(
          path,
          width: 72,
          height: 72,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => Icon(
            Icons.broken_image_rounded,
            color: home.linkTextColor,
            size: 40,
          ),
        );
      }
      final file = File(path);
      if (file.existsSync()) {
        return Image.file(
          file,
          width: 72,
          height: 72,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => Icon(
            Icons.broken_image_rounded,
            color: home.linkTextColor,
            size: 40,
          ),
        );
      }
    }

    return Icon(
      Icons.sticky_note_2_rounded,
      color: home.linkTextColor,
      size: 40,
    );
  }
}

class _TransformableTextLayer extends ConsumerStatefulWidget {
  const _TransformableTextLayer({
    super.key,
    required this.layer,
    required this.canvasSize,
    required this.isSelected,
    required this.onTap,
    required this.onUpdateLayer,
    required this.playbackPositionMs,
  });

  final TextLayer layer;
  final Size canvasSize;
  final bool isSelected;
  final VoidCallback onTap;
  final ValueChanged<TextLayer> onUpdateLayer;
  final int playbackPositionMs;

  @override
  ConsumerState<_TransformableTextLayer> createState() =>
      _TransformableTextLayerState();
}

class _TransformableTextLayerState
    extends ConsumerState<_TransformableTextLayer>
    with TickerProviderStateMixin {
  double _initialScale = 1.0;
  double _initialRotation = 0.0;
  Offset _initialPosition = Offset.zero;
  Offset _startDragPosition = Offset.zero;
  TextLayer? _dragLayer;
  late AnimationController _loopAnimationController;
  late Animation<double> _loopAnimation;
  late AnimationController _demoController;
  String? _demoKey;

  @override
  void initState() {
    super.initState();
    _loopAnimationController = AnimationController(
      duration: Duration(milliseconds: widget.layer.loopAnimationDurationMs),
      vsync: this,
    );
    _loopAnimation = CurvedAnimation(
      parent: _loopAnimationController,
      curve: Curves.easeInOut,
    );
    _demoController = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );

    _syncLoopController(forceRestart: true);
  }

  void _syncLoopController({bool forceRestart = false}) {
    final duration = Duration(
      milliseconds: widget.layer.loopAnimationDurationMs.clamp(100, 5000),
    );
    if (_loopAnimationController.duration != duration) {
      _loopAnimationController.duration = duration;
    }
    if (widget.layer.loopAnimation != 'none') {
      final reverse = widget.layer.loopAnimation == 'pulse' ||
          widget.layer.loopAnimation == 'bounce';
      if (!_loopAnimationController.isAnimating) {
        _loopAnimationController.repeat(reverse: reverse);
      } else if (forceRestart) {
        _loopAnimationController
          ..stop()
          ..reset()
          ..repeat(reverse: reverse);
      }
    } else {
      _loopAnimationController.stop();
      _loopAnimationController.reset();
    }
  }

  void _syncDemoController(LayerAnimationDemo? demo) {
    if (demo == null || demo.layerId != widget.layer.id) {
      if (_demoKey != null) {
        _demoKey = null;
        _demoController.stop();
        _demoController.reset();
      }
      return;
    }
    final key =
        '${demo.layerId}|${demo.phase}|${demo.startedAtMs}|${demo.durationMs}';
    if (key == _demoKey) return;
    _demoKey = key;
    _demoController.duration = Duration(
      milliseconds: demo.durationMs.clamp(120, 5000),
    );
    _demoController
      ..stop()
      ..reset();
    if (demo.phase == 'loop') {
      final reverse = widget.layer.loopAnimation == 'pulse' ||
          widget.layer.loopAnimation == 'bounce';
      _demoController.repeat(reverse: reverse);
    } else {
      unawaited(_demoController.forward());
    }
  }

  @override
  void didUpdateWidget(_TransformableTextLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dragLayer != null &&
        (widget.layer.x != oldWidget.layer.x ||
            widget.layer.y != oldWidget.layer.y ||
            widget.layer.scale != oldWidget.layer.scale ||
            widget.layer.rotation != oldWidget.layer.rotation)) {
      _dragLayer = null;
    }
    if (oldWidget.layer.loopAnimation != widget.layer.loopAnimation) {
      _syncLoopController(forceRestart: true);
    } else if (oldWidget.layer.loopAnimationDurationMs !=
        widget.layer.loopAnimationDurationMs) {
      _syncLoopController();
    }
  }

  @override
  void dispose() {
    _loopAnimationController.dispose();
    _demoController.dispose();
    super.dispose();
  }

  /// Calculate in animation progress (0 to 1) based on timeline position
  double _getInAnimationProgress(LayerAnimationDemo? demo) {
    if (demo != null) {
      if (demo.phase == 'in') return _demoController.value.clamp(0.0, 1.0);
      if (demo.phase == 'out' || demo.phase == 'loop') return 1.0;
    }
    if (widget.layer.inAnimation == 'none') return 1.0;

    final layerStart = widget.layer.timelineStartMs + widget.layer.trimStartMs;
    final progress = (widget.playbackPositionMs - layerStart) /
        widget.layer.inAnimationDurationMs;

    if (progress < 0) return 0.0;
    if (progress > 1) return 1.0;
    return progress.clamp(0.0, 1.0);
  }

  /// Calculate out animation progress (0 to 1) based on timeline position
  double _getOutAnimationProgress(LayerAnimationDemo? demo) {
    if (demo != null) {
      if (demo.phase == 'out') return _demoController.value.clamp(0.0, 1.0);
      return 0.0;
    }
    if (widget.layer.outAnimation == 'none') return 0.0;

    final layerEnd =
        widget.layer.timelineStartMs + widget.layer.effectiveTrimEndMs;
    final animationStart = layerEnd - widget.layer.outAnimationDurationMs;
    final progress = (widget.playbackPositionMs - animationStart) /
        widget.layer.outAnimationDurationMs;

    if (progress < 0) return 0.0;
    if (progress > 1) return 1.0;
    return progress.clamp(0.0, 1.0);
  }

  /// Get loop animation value (0 to 1, repeated)
  double _getLoopAnimationValue(LayerAnimationDemo? demo) {
    if (demo != null) {
      if (demo.phase == 'loop') return _demoController.value;
      return 0.0;
    }
    if (widget.layer.loopAnimation == 'none') return 0.0;
    return _loopAnimation.value;
  }

  /// Apply easing curve to animation progress
  double _easeOutCubic(double t) {
    return 1 - (1 - t) * (1 - t) * (1 - t);
  }

  double _easeInCubic(double t) {
    return t * t * t;
  }

  double _easeInOutCubic(double t) {
    return t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;
  }

  Color _parseColor(String hexColor) {
    try {
      if (hexColor.startsWith('#') && hexColor.length == 9) {
        final a = int.parse(hexColor.substring(1, 3), radix: 16);
        final r = int.parse(hexColor.substring(3, 5), radix: 16);
        final g = int.parse(hexColor.substring(5, 7), radix: 16);
        final b = int.parse(hexColor.substring(7, 9), radix: 16);
        return Color.fromARGB(a, r, g, b);
      } else if (hexColor.startsWith('#') && hexColor.length == 7) {
        return Color(int.parse(hexColor.substring(1), radix: 16) + 0xFF000000);
      }
      return Colors.white;
    } catch (_) {
      return Colors.white;
    }
  }

  TextAlign _getTextAlign(String alignment) {
    switch (alignment) {
      case 'left':
        return TextAlign.left;
      case 'right':
        return TextAlign.right;
      case 'center':
      default:
        return TextAlign.center;
    }
  }

  Widget _buildStyledText(TextLayer layer) {
    final fillColor = _parseColor(layer.color);
    final weight = layer.bold ? FontWeight.w700 : FontWeight.w400;
    final styleFlag = layer.italic ? FontStyle.italic : FontStyle.normal;
    final decoration =
        layer.underline ? TextDecoration.underline : TextDecoration.none;
    final shadows = layer.shadowEnabled
        ? <Shadow>[
            Shadow(
              color: _parseColor(layer.shadowColor)
                  .withValues(alpha: layer.shadowOpacity),
              blurRadius: layer.shadowBlur.toDouble(),
              offset: const Offset(0, 2),
            ),
          ]
        : null;
    final align = _getTextAlign(layer.alignment);
    final boxAlign = switch (layer.alignment) {
      'left' => Alignment.centerLeft,
      'right' => Alignment.centerRight,
      _ => Alignment.center,
    };
    // Cap wrap width only — do NOT force a full-screen box (breaks drag).
    final maxW = (widget.canvasSize.width * 0.9).clamp(80.0, 900.0);
    final fill = editorTextFontStyle(
      fontFamily: layer.fontFamily,
      fontSize: layer.fontSize.toDouble(),
      fontWeight: weight,
      fontStyle: styleFlag,
      color: fillColor,
      decoration: decoration,
      decorationColor: fillColor,
      shadows: shadows,
    );

    Widget buildLine(TextStyle style) {
      return ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW),
        child: Text(
          layer.text,
          style: style,
          textAlign: align,
          softWrap: true,
        ),
      );
    }

    if (layer.strokeWidth <= 0) {
      return buildLine(fill);
    }

    final strokeColor = _parseColor(layer.strokeColor);
    if (strokeColor.a <= 0) {
      return buildLine(fill);
    }

    final stroke = editorTextFontStyle(
      fontFamily: layer.fontFamily,
      fontSize: layer.fontSize.toDouble(),
      fontWeight: weight,
      fontStyle: styleFlag,
      decoration: decoration,
      decorationColor: strokeColor,
      foreground: Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = layer.strokeWidth.toDouble()
        ..color = strokeColor,
    );

    return Stack(
      alignment: boxAlign,
      children: [
        buildLine(stroke),
        buildLine(fill),
      ],
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final demo = ref.read(textAnimationDemoProvider);
    _syncDemoController(
      (demo != null && demo.layerId == widget.layer.id) ? demo : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final layer = _dragLayer ?? widget.layer;
    final halfW = widget.canvasSize.width / 2;
    final halfH = widget.canvasSize.height / 2;
    final bg = _parseColor(layer.backgroundColor);
    final demo = ref.watch(textAnimationDemoProvider);
    final activeDemo =
        (demo != null && demo.layerId == widget.layer.id) ? demo : null;

    ref.listen<LayerAnimationDemo?>(textAnimationDemoProvider, (prev, next) {
      _syncDemoController(
        (next != null && next.layerId == widget.layer.id) ? next : null,
      );
    });

    return AnimatedBuilder(
      animation: Listenable.merge([_loopAnimationController, _demoController]),
      builder: (context, _) {
        final inProgress = _easeOutCubic(
          _getInAnimationProgress(activeDemo),
        );
        final outProgress = _easeInCubic(
          _getOutAnimationProgress(activeDemo),
        );
        final loopValue = _getLoopAnimationValue(activeDemo);

        var animatedOpacity = layer.opacity;
        var animatedScale = layer.scale;
        var animatedOffset = Offset.zero;

        switch (layer.inAnimation) {
          case 'fade':
            animatedOpacity = layer.opacity * inProgress;
          case 'slideUp':
            animatedOffset = Offset(0, (1 - inProgress) * 100);
            animatedOpacity = layer.opacity * inProgress;
          case 'slideDown':
            animatedOffset = Offset(0, (1 - inProgress) * -100);
            animatedOpacity = layer.opacity * inProgress;
          case 'slideLeft':
            animatedOffset = Offset((1 - inProgress) * 100, 0);
            animatedOpacity = layer.opacity * inProgress;
          case 'slideRight':
            animatedOffset = Offset((1 - inProgress) * -100, 0);
            animatedOpacity = layer.opacity * inProgress;
          case 'zoom':
            animatedScale = layer.scale * (0.15 + 0.85 * inProgress);
            animatedOpacity = layer.opacity * inProgress;
          case 'pop':
            final popProgress = _easeOutCubic(inProgress);
            animatedScale = layer.scale * (0.5 + 0.5 * popProgress);
            animatedOpacity = layer.opacity * popProgress;
          case 'none':
          default:
            break;
        }

        switch (layer.outAnimation) {
          case 'fade':
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'slideUp':
            animatedOffset = animatedOffset + Offset(0, outProgress * -100);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'slideDown':
            animatedOffset = animatedOffset + Offset(0, outProgress * 100);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'slideLeft':
            animatedOffset =
                animatedOffset + Offset(outProgress * -100, 0);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'slideRight':
            animatedOffset = animatedOffset + Offset(outProgress * 100, 0);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'zoom':
            animatedScale = animatedScale * (1 - outProgress * 0.85);
            animatedOpacity = animatedOpacity * (1 - outProgress);
          case 'none':
          default:
            break;
        }

        switch (layer.loopAnimation) {
          case 'pulse':
            final pulseValue = 0.88 + 0.12 * _easeInOutCubic(loopValue);
            animatedScale = animatedScale * pulseValue;
          case 'bounce':
            final bounceValue = (1 - _easeInOutCubic(loopValue)) * -12;
            animatedOffset = animatedOffset + Offset(0, bounceValue);
          case 'shake':
            final shakeValue = math.sin(loopValue * math.pi * 2) * 8;
            animatedOffset = animatedOffset + Offset(shakeValue, 0);
          case 'none':
          default:
            break;
        }

        return Align(
          alignment:
              Alignment(layer.x.clamp(-1.0, 1.0), layer.y.clamp(-1.0, 1.0)),
          // Hang text from the position point by alignment (screen-relative).
          child: FractionalTranslation(
            translation: Offset(
              switch (layer.alignment) {
                'left' => 0.5,
                'right' => -0.5,
                _ => 0.0,
              },
              0.0,
            ),
            child: Transform.translate(
              offset: animatedOffset,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTap,
                onScaleStart: (details) {
                  // Select on drag start (same as stickers) so first gesture moves.
                  widget.onTap();
                  setState(() {
                    _dragLayer = layer;
                    _initialPosition = Offset(layer.x, layer.y);
                    _startDragPosition = details.focalPoint;
                    _initialScale = layer.scale;
                    _initialRotation = layer.rotation.toDouble();
                  });
                },
                onScaleUpdate: (details) {
                  if (_dragLayer == null) return;
                  final delta = details.focalPoint - _startDragPosition;
                  setState(() {
                    _dragLayer = _dragLayer!.copyWith(
                      x: (_initialPosition.dx + delta.dx / halfW)
                          .clamp(-1.0, 1.0),
                      y: (_initialPosition.dy + delta.dy / halfH)
                          .clamp(-1.0, 1.0),
                      scale: (_initialScale * details.scale).clamp(0.1, 5.0),
                      rotation: (_initialRotation +
                              details.rotation * (180 / math.pi))
                          .round(),
                    );
                  });
                },
                onScaleEnd: (_) {
                  final live = _dragLayer;
                  setState(() {
                    _dragLayer = null;
                    _initialPosition = Offset.zero;
                    _startDragPosition = Offset.zero;
                    _initialScale = 1.0;
                    _initialRotation = 0.0;
                  });
                  if (live != null) widget.onUpdateLayer(live);
                },
                child: Transform.rotate(
                  angle: layer.rotation * math.pi / 180,
                  child: Transform.scale(
                    alignment: switch (layer.alignment) {
                      'left' => Alignment.centerLeft,
                      'right' => Alignment.centerRight,
                      _ => Alignment.center,
                    },
                    scale: animatedScale,
                    child: Opacity(
                      opacity: animatedOpacity.clamp(0.0, 1.0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: bg.a > 0
                              ? bg
                              : (widget.isSelected
                                  ? home.linkTextColor.withValues(alpha: 0.12)
                                  : Colors.transparent),
                          borderRadius: BorderRadius.circular(8),
                          border: widget.isSelected
                              ? Border.all(
                                  color: home.linkTextColor,
                                  width: 2,
                                )
                              : null,
                        ),
                        child: _buildStyledText(layer),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _TransformablePipLayer extends StatefulWidget {
  const _TransformablePipLayer({
    super.key,
    required this.layer,
    required this.canvasSize,
    required this.isSelected,
    required this.playbackPositionMs,
    required this.onTap,
    required this.onUpdateLayer,
    this.isPlaying = false,
  });

  final PipLayer layer;
  final Size canvasSize;
  final bool isSelected;
  final int playbackPositionMs;
  final bool isPlaying;
  final VoidCallback onTap;
  final ValueChanged<PipLayer> onUpdateLayer;

  @override
  State<_TransformablePipLayer> createState() => _TransformablePipLayerState();
}

class _TransformablePipLayerState extends State<_TransformablePipLayer> {
  VideoPlayerController? _controller;
  Offset _dragStart = Offset.zero;
  Offset _origin = Offset.zero;
  PipLayer? _dragLayer;

  @override
  void initState() {
    super.initState();
    if (!widget.layer.isImage) {
      _initPlayer();
    }
  }

  Future<void> _initPlayer() async {
    if (widget.layer.isImage) return;
    final path = widget.layer.sourcePath;
    if (!File(path).existsSync()) return;
    final controller = VideoPlayerController.file(File(path));
    try {
      await controller.initialize();
      await controller.setVolume(0);
      await controller.setLooping(false);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
      await _syncToPlayhead();
    } catch (_) {
      await controller.dispose();
    }
  }

  Future<void> _syncToPlayhead() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final sourceMs = pipSourceMsAtTimeline(
      layer: widget.layer,
      timelineMs: widget.playbackPositionMs,
    );
    final target = Duration(milliseconds: sourceMs);
    final current = controller.value.position;
    if ((current.inMilliseconds - sourceMs).abs() > 120) {
      await controller.seekTo(target);
    }
    if (widget.isPlaying) {
      if (!controller.value.isPlaying) await controller.play();
    } else {
      if (controller.value.isPlaying) await controller.pause();
    }
  }

  @override
  void didUpdateWidget(covariant _TransformablePipLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.layer.isImage != widget.layer.isImage ||
        oldWidget.layer.sourcePath != widget.layer.sourcePath) {
      _controller?.dispose();
      _controller = null;
      if (!widget.layer.isImage) {
        _initPlayer();
      }
      return;
    }
    if (!widget.layer.isImage &&
        (oldWidget.playbackPositionMs != widget.playbackPositionMs ||
            oldWidget.isPlaying != widget.isPlaying)) {
      unawaited(_syncToPlayhead());
    }
    if (_dragLayer != null &&
        (widget.layer.x != oldWidget.layer.x ||
            widget.layer.y != oldWidget.layer.y ||
            widget.layer.scale != oldWidget.layer.scale)) {
      _dragLayer = null;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Widget _maskClip({required Widget child, required PipLayer layer}) {
    return switch (layer.mask) {
      PipMask.circle => ClipOval(child: child),
      PipMask.rounded => ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: child,
        ),
      PipMask.none => ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: child,
        ),
    };
  }

  Widget _mediaChild(PipLayer layer, VideoPlayerController? controller) {
    final inset = layer.cropInset.clamp(0.0, 0.4);
    final scale = 1.0 / (1.0 - 2 * inset).clamp(0.2, 1.0);

    Widget content;
    if (layer.isImage) {
      final path = layer.sourcePath;
      content = File(path).existsSync()
          ? Image.file(File(path), fit: BoxFit.cover)
          : const ColoredBox(
              color: Color(0xFF222222),
              child: Center(
                child: Icon(Icons.image_rounded, color: Colors.white70),
              ),
            );
    } else if (controller != null && controller.value.isInitialized) {
      content = FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: controller.value.size.width,
          height: controller.value.size.height,
          child: VideoPlayer(controller),
        ),
      );
    } else {
      final thumb = layer.thumbnailPath;
      content = thumb != null && File(thumb).existsSync()
          ? Image.file(File(thumb), fit: BoxFit.cover)
          : const ColoredBox(
              color: Color(0xFF222222),
              child: Center(
                child: Icon(
                  Icons.picture_in_picture_alt_rounded,
                  color: Colors.white70,
                ),
              ),
            );
    }

    if (inset > 0.001) {
      content = Transform.scale(scale: scale, child: content);
    }
    return content;
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final layer = _dragLayer ?? widget.layer;
    final layout = pipExportLayout(
      layer: layer,
      outputWidth: widget.canvasSize.width.round().clamp(1, 4096),
      outputHeight: widget.canvasSize.height.round().clamp(1, 4096),
    );
    final width = layout.width;
    final height = layout.height;
    final controller = _controller;

    return Align(
      alignment: Alignment(layer.x.clamp(-1.0, 1.0), layer.y.clamp(-1.0, 1.0)),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onPanStart: (details) {
          widget.onTap();
          _dragStart = details.globalPosition;
          _origin = Offset(layer.x, layer.y);
        },
        onPanUpdate: (details) {
          final dx = (details.globalPosition.dx - _dragStart.dx) /
              (widget.canvasSize.width / 2);
          final dy = (details.globalPosition.dy - _dragStart.dy) /
              (widget.canvasSize.height / 2);
          setState(() {
            _dragLayer = layer.copyWith(
              x: (_origin.dx + dx).clamp(-1.0, 1.0),
              y: (_origin.dy + dy).clamp(-1.0, 1.0),
            );
          });
        },
        onPanEnd: (_) {
          final next = _dragLayer;
          if (next != null) widget.onUpdateLayer(next);
        },
        child: Transform.rotate(
          angle: layer.rotation * math.pi / 180,
          child: Opacity(
            opacity: layer.opacity.clamp(0.0, 1.0),
            child: Container(
              width: width,
              height: height,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: layer.mask == PipMask.circle
                    ? null
                    : BorderRadius.circular(
                        layer.mask == PipMask.rounded ? 16 : 6,
                      ),
                shape: layer.mask == PipMask.circle
                    ? BoxShape.circle
                    : BoxShape.rectangle,
                border: Border.all(
                  color: widget.isSelected
                      ? home.linkTextColor
                      : Colors.white70,
                  width: widget.isSelected ? 2.5 : 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: _maskClip(
                layer: layer,
                child: _mediaChild(layer, controller),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
