// Keeps BGM / voiceover in sync with the video preview playback clock.

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../export/utils/audio_track_bake.dart';
import '../../projects/models/audio_track.dart';
import '../../projects/models/editor_project.dart';
import '../providers/editor_playback_provider.dart';
import '../providers/editor_provider.dart';
import '../utils/timeline_layout.dart';

/// Caches positive file-existence checks so the 120ms tick doesn't hit disk.
final Map<String, bool> _sourceExistsCache = {};

bool _sourceExists(String path) {
  if (_sourceExistsCache[path] == true) return true;
  final exists = File(path).existsSync();
  if (exists) _sourceExistsCache[path] = true;
  return exists;
}

/// Invisible binder: plays overlapping [AudioTrack]s with the video preview.
///
/// While the video is playing, music free-runs. We only seek on play/pause,
/// scrub, clip jumps, or large drift — per-frame seeks were chopping audio.
class EditorMusicPlaybackBinder extends ConsumerStatefulWidget {
  const EditorMusicPlaybackBinder({
    super.key,
    required this.project,
    required this.child,
  });

  final EditorProject project;
  final Widget child;

  @override
  ConsumerState<EditorMusicPlaybackBinder> createState() =>
      _EditorMusicPlaybackBinderState();
}

class _TrackPlayer {
  _TrackPlayer(this.trackId)
      : player = AudioPlayer(
          handleInterruptions: false,
          handleAudioSessionActivation: false,
        );

  final String trackId;
  final AudioPlayer player;
  String? loadedKey;
  bool outOfRange = true;
  int lastSeekMs = 0;
  double lastVolume = -1;
  double lastSpeed = 1;
  LoopMode lastLoop = LoopMode.off;
  bool disposed = false;

  Future<void> dispose() async {
    disposed = true;
    try {
      await player.stop();
    } catch (_) {}
    try {
      await player.dispose();
    } catch (_) {}
  }
}

/// Lookahead/lookbehind window (ms) for keeping [AudioPlayer] instances alive.
const int _kAudioActiveWindowMs = 4000;

class _EditorMusicPlaybackBinderState
    extends ConsumerState<EditorMusicPlaybackBinder> {
  final _players = <String, _TrackPlayer>{};
  final _bakedFxPaths = <String, String>{};
  final _bakingFxKeys = <String>{};
  Directory? _fxDir;
  Timer? _clock;
  bool _syncing = false;
  bool _resyncAfter = false;
  bool _forceAfter = false;

  String _fxKeyFor(AudioTrack track) =>
      '${track.id}|${track.sourcePath}|${track.trimStartMs}|${track.effectiveTrimEndMs}|'
      '${track.denoise}|${track.voiceEnhance}|${track.pitchSemitones}|'
      '${track.bassBoost}|${track.midBoost}|${track.trebleBoost}|'
      '${track.loudnessNormalize}|${track.speed}|${track.voiceEffect}';

  void _scheduleFxPrebakes(List<AudioTrack> tracks) {
    for (final track in tracks) {
      if (track.muted || !audioTrackNeedsPreviewFx(track)) continue;
      final key = _fxKeyFor(track);
      if (_bakedFxPaths.containsKey(key) || _bakingFxKeys.contains(key)) {
        continue;
      }
      if (!_sourceExists(track.sourcePath)) continue;
      _bakingFxKeys.add(key);
      unawaited(_prebakeTrackFx(track, key));
    }
  }

  Future<void> _prebakeTrackFx(AudioTrack track, String key) async {
    try {
      final dir = await _previewDir();
      final baked = await bakePreviewAudioFx(track: track, workDir: dir);
      if (baked != null && mounted) {
        _bakedFxPaths[key] = baked;
        unawaited(_syncAll(forceSeek: true));
      }
    } catch (_) {
      // Fallback to unbaked sourcePath on FFmpeg failure.
    } finally {
      _bakingFxKeys.remove(key);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scheduleFxPrebakes(widget.project.audioTracks);
      unawaited(_syncAll(forceSeek: true));
      _armClock();
    });
  }

  @override
  void didUpdateWidget(covariant EditorMusicPlaybackBinder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameMix(oldWidget.project, widget.project)) {
      _scheduleFxPrebakes(widget.project.audioTracks);
      unawaited(
        _syncAll(forceSeek: _sourceChanged(oldWidget.project)),
      );
    }
  }

  bool _sourceChanged(EditorProject a) {
    if (a.audioTracks.length != widget.project.audioTracks.length) return true;
    for (var i = 0; i < a.audioTracks.length; i++) {
      final x = a.audioTracks[i];
      final y = widget.project.audioTracks[i];
      if (x.id != y.id ||
          x.sourcePath != y.sourcePath ||
          x.trimStartMs != y.trimStartMs ||
          x.effectiveTrimEndMs != y.effectiveTrimEndMs ||
          x.timelineStartMs != y.timelineStartMs ||
          x.speed != y.speed ||
          x.loop != y.loop) {
        return true;
      }
    }
    return false;
  }

  bool _sameMix(EditorProject a, EditorProject b) {
    if (a.originalAudioVolume != b.originalAudioVolume ||
        a.originalAudioMuted != b.originalAudioMuted ||
        a.autoDuckMusic != b.autoDuckMusic) {
      return false;
    }
    if (a.audioTracks.length != b.audioTracks.length) return false;
    for (var i = 0; i < a.audioTracks.length; i++) {
      final x = a.audioTracks[i];
      final y = b.audioTracks[i];
      if (x.id != y.id ||
          x.sourcePath != y.sourcePath ||
          x.volume != y.volume ||
          x.muted != y.muted ||
          x.speed != y.speed ||
          x.fadeInMs != y.fadeInMs ||
          x.fadeOutMs != y.fadeOutMs ||
          x.denoise != y.denoise ||
          x.voiceEnhance != y.voiceEnhance ||
          x.pitchSemitones != y.pitchSemitones ||
          x.bassBoost != y.bassBoost ||
          x.midBoost != y.midBoost ||
          x.trebleBoost != y.trebleBoost ||
          x.loudnessNormalize != y.loudnessNormalize ||
          x.voiceEffect != y.voiceEffect ||
          x.loop != y.loop ||
          x.lane != y.lane ||
          x.timelineStartMs != y.timelineStartMs ||
          x.trimStartMs != y.trimStartMs ||
          x.effectiveTrimEndMs != y.effectiveTrimEndMs) {
        return false;
      }
    }
    return true;
  }

  int _timelineMs(EditorPlaybackState playback) {
    if (playback.isScrubbing || playback.playheadTimelineMs > 0) {
      return playback.playheadTimelineMs;
    }
    final clips = widget.project.videoClips;
    if (clips.isEmpty) return playback.playheadTimelineMs;
    final selected = ref
        .read(selectedClipIndexProvider(widget.project.id))
        .clamp(0, clips.length - 1);
    return videoSourceToTimelineMs(
      clip: clips[selected],
      sourceMs: playback.position.inMilliseconds,
    );
  }

  void _armClock() {
    _clock ??= Timer.periodic(const Duration(milliseconds: 120), (_) {
      if (!mounted) return;
      final playback = ref.read(editorPlaybackProvider);
      if (!playback.isPlaying || playback.isScrubbing) return;
      unawaited(_syncAll());
    });
  }

  Future<void> _syncAll({bool forceSeek = false}) async {
    if (_syncing) {
      _resyncAfter = true;
      _forceAfter = _forceAfter || forceSeek;
      return;
    }
    _syncing = true;
    try {
      var force = forceSeek;
      do {
        _resyncAfter = false;
        final useForce = force || _forceAfter;
        _forceAfter = false;
        force = false;
        await _syncBody(forceSeek: useForce);
      } while (_resyncAfter && mounted);
    } finally {
      _syncing = false;
    }
  }

  Future<Directory> _previewDir() async {
    final existing = _fxDir;
    if (existing != null) return existing;
    final tmp = await getTemporaryDirectory();
    final dir = Directory('${tmp.path}/clipkit_preview_fx');
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    _fxDir = dir;
    return dir;
  }

  Future<void> _syncBody({required bool forceSeek}) async {
    if (!mounted) return;
    final playback = ref.read(editorPlaybackProvider);
    final tracks = widget.project.audioTracks;
    final timelineMs = _timelineMs(playback);
    final videoEnd = videoTimelineEndMs(widget.project.videoClips);

    // Scope active AudioPlayers to tracks near the current playhead window so
    // distant tracks do not hold native audio decoders idle.
    final activeIds = <String>{};
    final activeTracks = <AudioTrack>[];
    for (final track in tracks) {
      if (track.muted) continue;
      final span = audioTimelineSpanMs(track, videoEndMs: videoEnd);
      final windowStart = track.timelineStartMs - _kAudioActiveWindowMs;
      final windowEnd = track.timelineStartMs + span + _kAudioActiveWindowMs;
      if (timelineMs >= windowStart && timelineMs <= windowEnd) {
        activeIds.add(track.id);
        activeTracks.add(track);
      }
    }

    for (final id in _players.keys.toList()) {
      if (!activeIds.contains(id)) {
        await _players.remove(id)?.dispose();
      }
    }
    for (final track in activeTracks) {
      _players.putIfAbsent(track.id, () => _TrackPlayer(track.id));
    }

    for (final track in activeTracks) {
      if (!mounted) return;
      final player = _players[track.id];
      if (player == null || player.disposed) continue;
      await _syncTrack(
        player,
        track,
        playback,
        forceSeek: forceSeek,
      );
    }
  }

  Future<void> _ensureSource(
    _TrackPlayer slot,
    AudioTrack track,
    String playPath,
    bool fxBaked,
  ) async {
    final key =
        '$playPath|${track.trimStartMs}|${track.effectiveTrimEndMs}|$fxBaked';
    if (slot.loadedKey == key) return;
    if (fxBaked) {
      await slot.player.setFilePath(playPath, preload: true);
    } else {
      await slot.player.setAudioSource(
        ClippingAudioSource(
          child: AudioSource.file(playPath),
          start: Duration(milliseconds: track.trimStartMs),
          end: Duration(milliseconds: track.effectiveTrimEndMs),
        ),
        preload: true,
      );
    }
    slot.loadedKey = key;
    slot.lastSeekMs = 0;
    // just_audio resets gain on source replace — force volume re-apply.
    slot.lastVolume = -1;
  }

  int _expectedLocalMs(AudioTrack track, int timelineMs) {
    var local = audioSourceMsAtTimeline(track: track, timelineMs: timelineMs) -
        track.trimStartMs;
    if (local < 0) local = 0;
    return local;
  }

  Future<void> _syncTrack(
    _TrackPlayer slot,
    AudioTrack track,
    EditorPlaybackState playback, {
    required bool forceSeek,
  }) async {
    if (slot.disposed) return;
    final timelineMs = _timelineMs(playback);
    final videoEnd = videoTimelineEndMs(widget.project.videoClips);
    final duckWindows = widget.project.autoDuckMusic
        ? voiceoverDuckWindows(widget.project.audioTracks)
        : const <({int startMs, int endMs})>[];
    final duck = timelineHasVoiceover(
      windows: duckWindows,
      timelineMs: timelineMs,
    );
    final draft = ref.read(liveMixDraftProvider);
    final mixTrack = draft?.trackVolumes.containsKey(track.id) == true
        ? track.copyWith(volume: resolveTrackPlaybackVolume(track, draft))
        : track;
    final span = audioTimelineSpanMs(mixTrack, videoEndMs: videoEnd);
    final start = track.timelineStartMs;
    final inRange = timelineMs >= start && timelineMs < start + span;
    final wantPlay = playback.isPlaying && !playback.isScrubbing && inRange;

    if (!inRange || track.muted || !_sourceExists(track.sourcePath)) {
      slot.outOfRange = true;
      try {
        if (slot.player.playing) await slot.player.pause();
      } catch (_) {}
      return;
    }

    var playPath = track.sourcePath;
    if (audioTrackNeedsPreviewFx(track)) {
      final fxKey = _fxKeyFor(track);
      final cachedBake = _bakedFxPaths[fxKey];
      if (cachedBake != null && _sourceExists(cachedBake)) {
        playPath = cachedBake;
      } else if (!_bakingFxKeys.contains(fxKey)) {
        _bakingFxKeys.add(fxKey);
        unawaited(_prebakeTrackFx(track, fxKey));
      }
    }
    if (slot.disposed) return;
    final fxBaked = playPath != track.sourcePath;
    try {
      await _ensureSource(slot, track, playPath, fxBaked);
    } catch (_) {
      slot.loadedKey = null;
      return;
    }
    if (slot.disposed) return;

    try {
      final speed = track.speed <= 0 ? 1.0 : track.speed.clamp(0.25, 4.0);
      if ((slot.lastSpeed - speed).abs() > 0.01) {
        await slot.player.setSpeed(speed);
        slot.lastSpeed = speed;
      }
      final loop = track.loop ? LoopMode.one : LoopMode.off;
      if (slot.lastLoop != loop) {
        await slot.player.setLoopMode(loop);
        slot.lastLoop = loop;
      }
    } catch (_) {}

    final targetVol = audioPlaybackVolumeAtTimeline(
      track: mixTrack,
      timelineMs: timelineMs,
      videoEndMs: videoEnd,
      duckUnderVoiceover: duck,
    );
    final clampedVol = targetVol.clamp(0.0, 1.0);
    if (slot.lastVolume < 0 || (slot.lastVolume - clampedVol).abs() >= 0.01) {
      try {
        await slot.player.setVolume(clampedVol);
        slot.lastVolume = clampedVol;
      } catch (_) {}
    }

    final expected = _expectedLocalMs(track, timelineMs);
    final drift = (slot.player.position.inMilliseconds - expected).abs();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final entering = slot.outOfRange;
    slot.outOfRange = false;
    final seek = previewAudioNeedsSeek(
          driftMs: drift,
          playing: wantPlay,
          scrubbing: playback.isScrubbing,
          forceSeek: forceSeek || entering,
          nowMs: nowMs,
          lastSeekMs: slot.lastSeekMs,
        );
    if (seek) {
      try {
        await slot.player.seek(Duration(milliseconds: expected));
        slot.lastSeekMs = nowMs;
      } catch (_) {}
    }

    try {
      if (wantPlay) {
        if (!slot.player.playing) {
          unawaited(slot.player.play());
        }
      } else if (slot.player.playing) {
        await slot.player.pause();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _clock?.cancel();
    for (final player in _players.values) {
      unawaited(player.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<LiveMixDraft?>(liveMixDraftProvider, (previous, next) {
      unawaited(_syncAll());
    });
    ref.listen<EditorPlaybackState>(editorPlaybackProvider, (prev, next) {
      final playChanged = prev?.isPlaying != next.isPlaying;
      final scrubChanged = prev?.isScrubbing != next.isScrubbing;
      final jumped = prev != null &&
          !next.isScrubbing &&
          (next.playheadTimelineMs - prev.playheadTimelineMs).abs() > 400;
      // Avoid firing forceSeek on every scrub pixel — pause on scrub start
      // and perform a single seek when scrubbing ends.
      if (playChanged || scrubChanged || jumped) {
        unawaited(
          _syncAll(
            forceSeek: playChanged || (scrubChanged && !next.isScrubbing) || jumped,
          ),
        );
      }
    });
    return widget.child;
  }
}
