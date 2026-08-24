// Keeps BGM in sync with the video preview playback clock.

import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../../projects/models/audio_track.dart';
import '../../projects/models/editor_project.dart';
import '../providers/editor_playback_provider.dart';

/// Invisible binder: plays the first [AudioTrack] alongside the video preview.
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

class _EditorMusicPlaybackBinderState
    extends ConsumerState<EditorMusicPlaybackBinder> {
  final AudioPlayer _player = AudioPlayer(
    handleInterruptions: false,
    handleAudioSessionActivation: false,
  );
  String? _loadedTrackId;
  bool _seeking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncSource());
  }

  @override
  void didUpdateWidget(covariant EditorMusicPlaybackBinder oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldIds = oldWidget.project.audioTracks.map((t) => t.id).join();
    final newIds = widget.project.audioTracks.map((t) => t.id).join();
    if (oldIds != newIds) {
      unawaited(_syncSource());
    }
  }

  AudioTrack? get _activeTrack {
    final tracks = widget.project.audioTracks;
    if (tracks.isEmpty) return null;
    return tracks.first;
  }

  Future<void> _syncSource() async {
    final track = _activeTrack;
    if (track == null) {
      _loadedTrackId = null;
      await _player.stop();
      return;
    }
    if (_loadedTrackId == track.id) return;
    if (!File(track.sourcePath).existsSync()) return;

    try {
      await _player.setFilePath(track.sourcePath);
      await _player.setVolume(track.volume.clamp(0.0, 1.0));
      if (track.trimStartMs > 0) {
        await _player.seek(Duration(milliseconds: track.trimStartMs));
      }
      _loadedTrackId = track.id;
      await _syncPlayback(ref.read(editorPlaybackProvider));
    } catch (_) {
      _loadedTrackId = null;
    }
  }

  Future<void> _syncPlayback(EditorPlaybackState playback) async {
    final track = _activeTrack;
    if (track == null || _loadedTrackId == null) return;

    final targetVol = track.volume.clamp(0.0, 1.0);
    if ((_player.volume - targetVol).abs() > 0.01) {
      await _player.setVolume(targetVol);
    }

    final timelineMs = playback.position.inMilliseconds;
    final localMs = timelineMs - track.timelineStartMs + track.trimStartMs;
    final endMs = track.effectiveTrimEndMs;

    if (localMs < track.trimStartMs || localMs >= endMs) {
      if (_player.playing) await _player.pause();
      return;
    }

    final target = Duration(milliseconds: localMs);
    final current = _player.position;
    if (!_seeking &&
        (current - target).abs() > const Duration(milliseconds: 350)) {
      _seeking = true;
      try {
        await _player.seek(target);
      } finally {
        _seeking = false;
      }
    }

    if (playback.isPlaying) {
      if (!_player.playing) await _player.play();
    } else if (_player.playing) {
      await _player.pause();
    }
  }

  @override
  void dispose() {
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<EditorPlaybackState>(editorPlaybackProvider, (_, next) {
      unawaited(_syncPlayback(next));
    });
    return widget.child;
  }
}
