// Editor screen — InShot-style chrome: preview, tools, timeline, export.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_result.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/widgets/custom_button.dart';
import '../../../core/widgets/custom_dialog.dart';
import '../../../core/widgets/error_state_widget.dart';
import '../../../core/widgets/loading_indicator.dart';
import '../../export/widgets/export_sheet.dart';
import '../../projects/models/audio_track.dart';
import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/clip_transition.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/models/overlay_stack.dart';
import '../../projects/models/sticker.dart' as sticker_model;
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../../projects/providers/projects_provider.dart';
import '../../projects/widgets/editor_home_background.dart';
import '../providers/editor_action_provider.dart';
import '../providers/editor_playback_provider.dart';
import '../providers/editor_provider.dart';
import '../providers/recent_text_styles_provider.dart';
import '../utils/timeline_layout.dart';
import '../widgets/editor_audio_clip_fade_panel.dart';
import '../widgets/editor_audio_clip_panel.dart';
import '../widgets/editor_audio_clip_speed_panel.dart';
import '../widgets/editor_video_clip_panel.dart';
import '../widgets/editor_video_clip_rotate_panel.dart';
import '../widgets/editor_video_speed_panel.dart';
import '../widgets/editor_audio_clip_tone_panel.dart';
import '../widgets/editor_audio_clip_trim_panel.dart';
import '../widgets/editor_audio_clip_volume_panel.dart';
import '../widgets/editor_sticker_controls.dart';
import '../widgets/editor_sticker_panel.dart';
import '../widgets/editor_sticker_transform_panel.dart';
import '../widgets/editor_filter_panel.dart';
import '../widgets/editor_text_animation_panel.dart';
import '../widgets/editor_audio_panel.dart';
import '../widgets/editor_audio_record_panel.dart';
import '../widgets/editor_effects_panel.dart';
import '../widgets/editor_extract_audio_panel.dart';
import '../widgets/editor_canvas_frame.dart';
import '../widgets/editor_canvas_panel.dart';
import '../widgets/editor_crop_panel.dart';
import '../widgets/editor_music_playback_binder.dart';
import '../widgets/editor_pip_panel.dart';
import '../widgets/editor_playback_bar.dart';
import '../widgets/editor_text_input_dialog.dart';
import '../widgets/editor_text_panel.dart';
import '../widgets/editor_text_style_panel.dart';
import '../widgets/editor_text_style_sheets.dart';
import '../widgets/editor_text_transform_panel.dart';
import '../widgets/editor_timeline_dock.dart';
import '../widgets/editor_tool_bar.dart';
import '../widgets/editor_transition_panel.dart';
import '../widgets/editor_tool_panel_shell.dart';
import '../widgets/editor_top_bar.dart';
import '../widgets/editor_video_preview.dart';
import '../widgets/editor_volume_panel.dart';
import 'editor_music_browser_screen.dart';
import 'editor_sound_effects_screen.dart';

/// Loads [projectId] and shows the InShot-style editor shell.
class EditorScreen extends ConsumerStatefulWidget {
  /// Creates the editor for [projectId].
  const EditorScreen({super.key, required this.projectId});

  /// Local project id from [AppRoutes.editorPath].
  final String projectId;

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  /// Keeps the video controller alive across canvas/crop panel rebuilds.
  final GlobalKey _previewKey = GlobalKey();

  ProjectCanvas? _canvasDraft;
  CropDraft? _cropDraft;
  bool _audioOpen = false;
  bool _volumeOpen = false;
  bool _recordOpen = false;
  bool _extractOpen = false;
  bool _extracting = false;
  double _extractProgress = 0;
  String? _extractError;
  EditorAudioAction _audioSelected = EditorAudioAction.music;
  EditorAudioClipAction? _audioClipSubpanel;
  bool _textOpen = false;
  EditorTextAction _textSelected = EditorTextAction.addText;
  bool _textStyleOpen = false;
  bool _textTransformOpen = false;
  bool _textTimelineTrimMode = false;
  bool _textAnimationOpen = false;
  bool _stickerOpen = false;
  EditorStickerAction _stickerSelected = EditorStickerAction.addSticker;
  bool _stickerTransformOpen = false;
  bool _stickerAnimationOpen = false;
  bool _stickerTimelineTrimMode = false;
  bool _stickerReplaceMode = false;
  bool _stickerBrowserOpen = true;
  bool _filterOpen = false;
  bool _effectOpen = false;
  bool _transitionOpen = false;
  bool _videoSpeedOpen = false;
  bool _pipOpen = false;
  bool _videoClipActionsOpen = false;
  EditorVideoClipAction? _videoClipSubpanel;
  bool _reverseBusy = false;
  double _pinchBaseScale = 0;
  Timer? _mixDebounce;
  Timer? _filterDebounce;
  Timer? _textDebounce;
  Timer? _stickerDebounce;
  int _recordOriginTimelineMs = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(analyticsServiceProvider).logScreenView('editor');
    });
  }

  @override
  void dispose() {
    _mixDebounce?.cancel();
    _filterDebounce?.cancel();
    _textDebounce?.cancel();
    _stickerDebounce?.cancel();
    super.dispose();
  }

  Future<void> _importVideos() async {
    await ref.read(editorActionProvider.notifier).importVideos(
          projectId: widget.projectId,
          context: context,
        );
  }

  void _afterBuild(VoidCallback fn) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      fn();
    });
  }

  void _clearToolDrafts() {
    setState(() {
      _canvasDraft = null;
      _cropDraft = null;
      _audioOpen = false;
      _volumeOpen = false;
      _recordOpen = false;
      _extractOpen = false;
      _extracting = false;
      _extractProgress = 0;
      _extractError = null;
      _audioSelected = EditorAudioAction.music;
      _audioClipSubpanel = null;
      _textOpen = false;
      _textSelected = EditorTextAction.addText;
      _textStyleOpen = false;
      _textTransformOpen = false;
      _textAnimationOpen = false;
      _textTimelineTrimMode = false;
      _stickerOpen = false;
      _stickerSelected = EditorStickerAction.addSticker;
      _stickerTransformOpen = false;
      _stickerAnimationOpen = false;
      _stickerTimelineTrimMode = false;
      _stickerReplaceMode = false;
      _stickerBrowserOpen = true;
      _filterOpen = false;
      _effectOpen = false;
      _transitionOpen = false;
      _videoSpeedOpen = false;
      _pipOpen = false;
      _videoClipActionsOpen = false;
      _videoClipSubpanel = null;
    });
    try {
      ref.read(editorPlaybackProvider.notifier).forceClearScrub();
    } catch (_) {}
    ref.read(selectedOriginalAudioProvider(widget.projectId).notifier).state =
        false;
    ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(audioLanesExpandedProvider.notifier).state = false;
    ref.read(selectedEditorToolProvider.notifier).state = null;
    ref.read(pendingVisualEffectProvider.notifier).state = null;
    ref.read(draftPreviewLookProvider.notifier).state = null;
    ref.read(draftClipFilterProvider.notifier).state = null;
    ref.read(draftClipTintProvider.notifier).state = null;
    ref.read(liveTextLayerProvider.notifier).state = null;
    ref.read(textAnimationDemoProvider.notifier).state = null;
    ref.read(stickerAnimationDemoProvider.notifier).state = null;
    ref.read(liveStickerTimelineLayerProvider.notifier).state = null;
    ref.read(liveMixDraftProvider.notifier).state = null;
  }

  void _openCanvas(EditorProject project) {
    setState(() {
      _cropDraft = null;
      _audioOpen = false;
      _volumeOpen = false;
      _recordOpen = false;
      _textOpen = false;
      _stickerOpen = false;
      _pipOpen = false;
      _canvasDraft = project.canvas;
      _audioClipSubpanel = null;
    });
    ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(selectedOriginalAudioProvider(widget.projectId).notifier).state =
        false;
    ref.read(audioLanesExpandedProvider.notifier).state = false;
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.canvas;
  }

  void _openAudio() {
    setState(() {
      _canvasDraft = null;
      _cropDraft = null;
      _audioOpen = true;
      _volumeOpen = false;
      _recordOpen = false;
      _audioSelected = EditorAudioAction.music;
      _textOpen = false;
      _stickerOpen = false;
      _pipOpen = false;
    });
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.audio;
    ref.read(audioLanesExpandedProvider.notifier).state = true;
  }

  void _openEffect() {
    setState(() {
      _canvasDraft = null;
      _cropDraft = null;
      _audioOpen = false;
      _textOpen = false;
      _stickerOpen = false;
      _pipOpen = false;
      _filterOpen = false;
      _effectOpen = true;
      _transitionOpen = false;
    });
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.effect;
  }

  Future<void> _openMusicBrowser({String? replaceTrackId}) async {
    final project =
        await ref.read(editorProjectProvider(widget.projectId).future);
    if (!mounted) return;
    final result = await Navigator.of(context, rootNavigator: true).push<
        MusicBrowserResult>(
      MaterialPageRoute(
        builder: (_) => EditorMusicBrowserScreen(
          projectId: widget.projectId,
          replaceTrackId: replaceTrackId,
          playheadTimelineMs: _playheadTimelineMs(project),
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      _audioOpen = true;
      _volumeOpen = false;
      _recordOpen = false;
      _audioSelected = EditorAudioAction.music;
    });
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.audio;
    ref.read(audioLanesExpandedProvider.notifier).state = true;
    if (result?.added == true) {
      final updated =
          await ref.read(editorProjectProvider(widget.projectId).future);
      if (!mounted) return;
      if (replaceTrackId != null) {
        ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
            replaceTrackId;
      } else if (updated.audioTracks.isNotEmpty) {
        ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
            updated.audioTracks.last.id;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            replaceTrackId == null
                ? 'Music added to video at playhead'
                : 'Audio clip replaced',
          ),
        ),
      );
    }
  }

  // Crop open path.
  void _openCrop(EditorProject project) {
    final clips = project.videoClips;
    if (clips.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add a clip first')),
      );
      return;
    }
    final index = ref
        .read(selectedClipIndexProvider(project.id))
        .clamp(0, clips.length - 1);
    final clip = clips[index];
    setState(() {
      _canvasDraft = null;
      _audioOpen = false;
      _volumeOpen = false;
      _recordOpen = false;
      _cropDraft = CropDraft(
        aspect: _aspectFromKey(clip.cropAspectKey),
        zoom: clip.cropZoom,
        offsetX: clip.cropOffsetX,
        offsetY: clip.cropOffsetY,
      );
    });
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.edit;
  }

  CropAspectOption _aspectFromKey(String? key) {
    if (key == null) return CropAspectOption.original;
    for (final option in CropAspectOption.values) {
      if (option.name == key || option.label == key) return option;
    }
    return CropAspectOption.original;
  }

  Future<void> _confirmCanvas(EditorProject project) async {
    final draft = _canvasDraft;
    if (draft == null) {
      _clearToolDrafts();
      return;
    }
    final saved = project.canvas;
    if (draft.preset == saved.preset &&
        draft.contentScale == saved.contentScale &&
        draft.contentOffsetX == saved.contentOffsetX &&
        draft.contentOffsetY == saved.contentOffsetY) {
      _clearToolDrafts();
      return;
    }

    final updated = project.copyWith(canvas: draft);
    final save =
        await ref.read(projectRepositoryProvider).saveProject(updated);
    if (!mounted) return;
    switch (save) {
      case Success():
        ref.invalidate(editorProjectProvider(widget.projectId));
        ref.invalidate(projectsListProvider);
        _clearToolDrafts();
      case Failure(:final message):
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
    }
  }

  Future<void> _confirmCrop(EditorProject project) async {
    final draft = _cropDraft;
    if (draft == null) {
      _clearToolDrafts();
      return;
    }
    final clips = project.videoClips;
    if (clips.isEmpty) {
      _clearToolDrafts();
      return;
    }
    final index = ref
        .read(selectedClipIndexProvider(project.id))
        .clamp(0, clips.length - 1);
    final clip = clips[index];
    final nextClip = clip.copyWith(
      cropZoom: draft.zoom,
      cropOffsetX: draft.offsetX,
      cropOffsetY: draft.offsetY,
      cropAspectKey: draft.aspect.name,
      rotation: (clip.rotation + draft.rotationDegrees) % 360,
    );
    final nextClips = [...clips];
    nextClips[index] = nextClip;
    final updated = project.copyWith(videoClips: nextClips);
    final save =
        await ref.read(projectRepositoryProvider).saveProject(updated);
    if (!mounted) return;
    switch (save) {
      case Success():
        ref.invalidate(editorProjectProvider(widget.projectId));
        ref.invalidate(projectsListProvider);
        _clearToolDrafts();
      case Failure(:final message):
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
    }
  }

  void _onToolTap(EditorTool tool, bool available, EditorProject project) {
    if (tool == EditorTool.canvas) {
      if (_canvasDraft != null) {
        _clearToolDrafts();
      } else {
        _openCanvas(project);
      }
      return;
    }

    if (tool == EditorTool.audio) {
      if (_audioOpen) {
        _clearToolDrafts();
      } else {
        _openAudio();
      }
      return;
    }

    if (tool == EditorTool.text) {
      if (_textOpen) {
        _clearToolDrafts();
      } else {
        _openText();
      }
      return;
    }

    if (tool == EditorTool.sticker) {
      if (_stickerOpen) {
        _clearToolDrafts();
      } else {
        _openSticker();
      }
      return;
    }

    if (tool == EditorTool.effect) {
      if (_effectOpen) {
        _clearToolDrafts();
      } else {
        _openEffect();
      }
      return;
    }

    if (tool == EditorTool.speed) {
      final audioId = ref.read(selectedAudioTrackIdProvider(widget.projectId));
      if (audioId != null) {
        setState(() {
          _audioOpen = true;
          _audioClipSubpanel = EditorAudioClipAction.speed;
          _videoSpeedOpen = false;
        });
        ref.read(selectedEditorToolProvider.notifier).state = EditorTool.audio;
        return;
      }
      if (project.videoClips.isEmpty) return;
      setState(() {
        _videoSpeedOpen = true;
        _audioOpen = false;
        _audioClipSubpanel = null;
      });
      ref.read(selectedEditorToolProvider.notifier).state = EditorTool.speed;
      return;
    }

    if (tool == EditorTool.filter) {
      if (_filterOpen) {
        _clearToolDrafts();
      } else {
        _openFilter(project);
      }
      return;
    }

    if (tool == EditorTool.transition) {
      if (_transitionOpen) {
        _clearToolDrafts();
      } else {
        _openTransition(project);
      }
      return;
    }

    if (tool == EditorTool.pip) {
      if (_pipOpen) {
        _clearToolDrafts();
      } else {
        _openPip();
      }
      return;
    }

    if (tool == EditorTool.edit) {
      if (_cropDraft != null) {
        _clearToolDrafts();
      } else {
        _openCrop(project);
      }
      return;
    }

    if (_canvasDraft != null ||
        _cropDraft != null ||
        _audioOpen ||
        _textOpen ||
        _stickerOpen ||
        _pipOpen) {
      _clearToolDrafts();
    }

    if (!available) {
      ref.read(selectedEditorToolProvider.notifier).state = null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${_toolLabel(tool)} coming soon')),
      );
    }
  }

  void _onSelectOriginalAudio() {
    setState(() {
      _audioOpen = true;
      _volumeOpen = true;
      _recordOpen = false;
      _extractOpen = false;
      _audioClipSubpanel = null;
      _audioSelected = EditorAudioAction.volume;
    });
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.audio;
  }

  void _onAudioAction(EditorAudioAction action) {
    setState(() {
      _audioSelected = action;
      _recordOpen = action == EditorAudioAction.record;
      _extractOpen = action == EditorAudioAction.extractAudio;
      _volumeOpen = action == EditorAudioAction.volume;
      if (action == EditorAudioAction.record ||
          action == EditorAudioAction.extractAudio ||
          action == EditorAudioAction.volume) {
        _extracting = false;
        _extractProgress = 0;
        _extractError = null;
      }
    });
    if (action == EditorAudioAction.volume) {
      return;
    }
    if (action == EditorAudioAction.music) {
      final playback = ref.read(editorPlaybackProvider);
      if (playback.isPlaying) {
        ref.read(editorPlaybackProvider.notifier).togglePlayPause();
      }
      unawaited(_openMusicBrowser());
    }
    if (action == EditorAudioAction.effects) {
      final playback = ref.read(editorPlaybackProvider);
      if (playback.isPlaying) {
        ref.read(editorPlaybackProvider.notifier).togglePlayPause();
      }
      unawaited(_openSoundEffects());
    }
    if (action == EditorAudioAction.record) {
      final project = ref.read(editorProjectProvider(widget.projectId)).value;
      if (project != null) {
        _recordOriginTimelineMs = _playheadTimelineMs(project);
      }
      final playback = ref.read(editorPlaybackProvider);
      if (playback.isPlaying) {
        ref.read(editorPlaybackProvider.notifier).togglePlayPause();
      }
    }
  }

  Future<void> _openSoundEffects() async {
    final project =
        await ref.read(editorProjectProvider(widget.projectId).future);
    if (!mounted) return;
    final result = await Navigator.of(context, rootNavigator: true)
        .push<SoundEffectsResult>(
      MaterialPageRoute(
        builder: (_) => EditorSoundEffectsScreen(
          projectId: widget.projectId,
          playheadTimelineMs: _playheadTimelineMs(project),
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      _audioOpen = true;
      _recordOpen = false;
      _extractOpen = false;
      _audioSelected = EditorAudioAction.effects;
    });
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.audio;
    if (result?.added == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Effect added to timeline')),
      );
    }
  }

  Future<void> _extractSelectedClip(EditorProject project) async {
    final clips = project.videoClips;
    if (clips.isEmpty || _extracting) return;
    final index = ref
        .read(selectedClipIndexProvider(project.id))
        .clamp(0, clips.length - 1);
    final clip = clips[index];
    setState(() {
      _extracting = true;
      _extractProgress = 0.05;
      _extractError = null;
    });
    final ok = await ref.read(editorActionProvider.notifier).extractAudioFromClip(
          projectId: widget.projectId,
          clipId: clip.id,
          onProgress: (value) {
            if (!mounted) return;
            setState(() => _extractProgress = value);
          },
        );
    if (!mounted) return;
    setState(() {
      _extracting = false;
      if (ok) {
        _extractProgress = 1;
        _extractError = null;
      } else {
        _extractError = 'Could not extract audio from this video.';
      }
    });
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Extracted audio added to Track 1')),
      );
      Future<void>.delayed(const Duration(milliseconds: 1400), () {
        if (!mounted) return;
        ref.read(highlightedAudioTrackIdProvider.notifier).state = null;
      });
    }
  }

  Future<void> _onAudioClipAction({
    required EditorAudioClipAction action,
    required AudioTrack track,
    required EditorProject project,
  }) async {
    final actions = ref.read(editorActionProvider.notifier);
    switch (action) {
      case EditorAudioClipAction.volume:
      case EditorAudioClipAction.trim:
      case EditorAudioClipAction.fade:
      case EditorAudioClipAction.speed:
      case EditorAudioClipAction.tone:
        setState(() => _audioClipSubpanel = action);
      case EditorAudioClipAction.split:
        final ok = await actions.splitAudioTrack(
          projectId: widget.projectId,
          trackId: track.id,
          playheadTimelineMs: _playheadTimelineMs(project),
        );
        if (!mounted) return;
        if (!ok) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Move the playhead over the clip to split'),
            ),
          );
        }
      case EditorAudioClipAction.replace:
        unawaited(_openMusicBrowser(replaceTrackId: track.id));
      case EditorAudioClipAction.duplicate:
        await actions.duplicateAudioTrack(
          projectId: widget.projectId,
          trackId: track.id,
        );
      case EditorAudioClipAction.delete:
        await actions.deleteAudioTrack(
          projectId: widget.projectId,
          trackId: track.id,
        );
        if (mounted) setState(() => _audioClipSubpanel = null);
    }
  }

  void _deselectAudioClip() {
    ref.read(selectedOriginalAudioProvider(widget.projectId).notifier).state =
        false;
    ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(audioLanesExpandedProvider.notifier).state = false;
    setState(() => _audioClipSubpanel = null);
  }

  void _onVideoClipTap(int index) {
    _clearToolDrafts();
    if (!mounted) return;
    ref.read(selectedClipIndexProvider(widget.projectId).notifier).state =
        index;
    setState(() => _videoClipActionsOpen = true);
  }

  void _deselectVideoClip() {
    setState(() {
      _videoClipActionsOpen = false;
      _videoClipSubpanel = null;
    });
  }

  Future<void> _onVideoClipRotateAction({
    required EditorVideoClipRotateAction action,
    required EditorProject project,
  }) async {
    final clips = project.videoClips;
    if (clips.isEmpty) return;
    final index = ref
        .read(selectedClipIndexProvider(project.id))
        .clamp(0, clips.length - 1);
    final clip = clips[index];
    final actions = ref.read(editorActionProvider.notifier);
    switch (action) {
      case EditorVideoClipRotateAction.flip:
        await actions.updateVideoClipOrientation(
          projectId: widget.projectId,
          clipId: clip.id,
          flipHorizontal: !clip.flipHorizontal,
        );
      case EditorVideoClipRotateAction.rotate:
        await actions.updateVideoClipOrientation(
          projectId: widget.projectId,
          clipId: clip.id,
          rotation: clip.rotation + 90,
        );
    }
  }

  Future<void> _onVideoClipAction({
    required EditorVideoClipAction action,
    required EditorProject project,
  }) async {
    final clips = project.videoClips;
    if (clips.isEmpty) return;
    final index = ref
        .read(selectedClipIndexProvider(project.id))
        .clamp(0, clips.length - 1);
    final clip = clips[index];
    final actions = ref.read(editorActionProvider.notifier);

    switch (action) {
      case EditorVideoClipAction.rotate:
        setState(() => _videoClipSubpanel = EditorVideoClipAction.rotate);
      case EditorVideoClipAction.reverse:
        setState(() => _reverseBusy = true);
        final messenger = ScaffoldMessenger.of(context);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              clip.reversed ? 'Turning reverse off…' : 'Reversing clip…',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
        var ok = false;
        try {
          ok = await actions.toggleVideoClipReverse(
            projectId: widget.projectId,
            clipId: clip.id,
          );
        } catch (_) {
          ok = false;
        } finally {
          if (mounted) {
            setState(() => _reverseBusy = false);
            try {
              ref.read(editorPlaybackProvider.notifier).recoverPlayback();
            } catch (_) {}
          }
        }
        if (!mounted) return;
        if (!ok) {
          messenger.showSnackBar(
            const SnackBar(content: Text('Could not reverse this clip.')),
          );
        }
      case EditorVideoClipAction.split:
        final ok = await actions.splitVideoClip(
          projectId: widget.projectId,
          clipId: clip.id,
          playheadTimelineMs: _playheadTimelineMs(project),
        );
        if (!mounted) return;
        if (!ok) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Move the playhead over the clip to split'),
            ),
          );
        }
      case EditorVideoClipAction.duplicate:
        final ok = await actions.duplicateClip(
          projectId: widget.projectId,
          clipId: clip.id,
        );
        if (!mounted) return;
        if (ok) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Clip duplicated')),
          );
        }
      case EditorVideoClipAction.delete:
        final confirmed = await showCustomDialog(
          context: context,
          title: 'Delete clip?',
          message: 'This clip will be removed from the timeline.',
          confirmLabel: 'Delete',
          cancelLabel: 'Cancel',
          isDestructive: true,
        );
        if (confirmed != true || !mounted) return;
        final ok = await actions.deleteClip(
          projectId: widget.projectId,
          clipId: clip.id,
        );
        if (!mounted) return;
        if (ok) {
          setState(() {
            _videoClipActionsOpen = false;
            _videoClipSubpanel = null;
          });
        }
    }
  }

  Widget _videoClipDock({
    required EditorProject project,
    required bool isImporting,
  }) {
    final clips = project.videoClips;
    final index = ref
        .watch(selectedClipIndexProvider(project.id))
        .clamp(0, math.max(0, clips.length - 1))
        .toInt();
    final selected = clips.isEmpty ? null : clips[index];
    final rotateOpen = _videoClipSubpanel == EditorVideoClipAction.rotate;
    return Column(
      key: const ValueKey('video-clip-dock'),
      mainAxisSize: MainAxisSize.min,
      children: [
        if (rotateOpen && selected != null)
          EditorVideoClipRotatePanel(
            flipHorizontal: selected.flipHorizontal,
            rotationDegrees: selected.rotation,
            onConfirm: _deselectVideoClip,
            onBack: () => setState(() => _videoClipSubpanel = null),
            onAction: (action) => unawaited(
              _onVideoClipRotateAction(action: action, project: project),
            ),
          )
        else
          EditorVideoClipPanel(
            onConfirm: _deselectVideoClip,
            canDelete: clips.isNotEmpty,
            reversed: selected?.reversed ?? false,
            reverseBusy: _reverseBusy,
            rotateSelected: rotateOpen,
            onAction: (action) => unawaited(
              _onVideoClipAction(action: action, project: project),
            ),
          ),
        EditorTimelineDock(
          projectId: project.id,
          clips: clips,
          audioTracks: project.audioTracks,
          textLayers: project.textLayers,
          stickerLayers: project.stickerLayers,
          isAdding: isImporting,
          onAddMedia: _importVideos,
          onSelectOriginalAudio: _onSelectOriginalAudio,
          onVideoClipTap: _onVideoClipTap,
          showAudioLanes: true,
          textTrimMode: false,
        ),
      ],
    );
  }

  int _playheadTimelineMs(EditorProject project) {
    final playback = ref.read(editorPlaybackProvider);
    if (playback.playheadTimelineMs > 0 || playback.isScrubbing) {
      return playback.playheadTimelineMs;
    }
    final clips = project.videoClips;
    if (clips.isEmpty) return 0;
    final index = ref
        .read(selectedClipIndexProvider(project.id))
        .clamp(0, clips.length - 1);
    final clip = clips[index];
    return videoSourceToTimelineMs(
      clip: clip,
      sourceMs: playback.position.inMilliseconds,
    );
  }

  Future<void> _splitAtPlayhead(EditorProject project) async {
    final actions = ref.read(editorActionProvider.notifier);
    final playhead = _playheadTimelineMs(project);
    final audioId = ref.read(selectedAudioTrackIdProvider(project.id));
    if (audioId != null) {
      final ok = await actions.splitAudioTrack(
        projectId: widget.projectId,
        trackId: audioId,
        playheadTimelineMs: playhead,
      );
      if (!mounted) return;
      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Move the playhead over the clip to split'),
          ),
        );
      }
      return;
    }
    final clips = project.videoClips;
    if (clips.isEmpty) return;
    final index = ref
        .read(selectedClipIndexProvider(project.id))
        .clamp(0, clips.length - 1);
    final ok = await actions.splitVideoClip(
      projectId: widget.projectId,
      clipId: clips[index].id,
      playheadTimelineMs: playhead,
    );
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Move the playhead over the clip to split'),
        ),
      );
    }
  }

  void _scheduleMixUpdate(VoidCallback save) {
    _mixDebounce?.cancel();
    _mixDebounce = Timer(const Duration(milliseconds: 150), save);
  }

  void _previewOriginalVolume(double volume) {
    ref.read(liveMixDraftProvider.notifier).state =
        (ref.read(liveMixDraftProvider) ?? const LiveMixDraft()).copyWith(
      originalVolume: volume.clamp(0.0, 1.0),
      originalMuted: false,
    );
  }

  void _commitOriginalVolume(double volume) {
    _mixDebounce?.cancel();
    unawaited(
      ref.read(editorActionProvider.notifier).updateOriginalAudio(
            projectId: widget.projectId,
            volume: volume.clamp(0.0, 1.0),
            muted: false,
          ),
    );
  }

  void _scheduleOriginalVolumeSave(double volume) {
    _scheduleMixUpdate(() {
      unawaited(
        ref.read(editorActionProvider.notifier).updateOriginalAudio(
              projectId: widget.projectId,
              volume: volume.clamp(0.0, 1.0),
              muted: false,
            ),
      );
    });
  }

  void _previewTrackVolume(String trackId, double volume) {
    ref.read(liveMixDraftProvider.notifier).state =
        (ref.read(liveMixDraftProvider) ?? const LiveMixDraft())
            .withTrackVolume(trackId, volume.clamp(0.0, 1.0));
  }

  void _commitTrackVolume(String trackId, double volume) {
    _mixDebounce?.cancel();
    unawaited(
      ref.read(editorActionProvider.notifier).updateAudioTrack(
            projectId: widget.projectId,
            trackId: trackId,
            volume: volume.clamp(0.0, 1.0),
            muted: false,
          ),
    );
  }

  void _scheduleTrackVolumeSave(String trackId, double volume) {
    _scheduleMixUpdate(() {
      unawaited(
        ref.read(editorActionProvider.notifier).updateAudioTrack(
              projectId: widget.projectId,
              trackId: trackId,
              volume: volume.clamp(0.0, 1.0),
              muted: false,
            ),
      );
    });
  }

  void _scheduleClipFilterSave({
    required String clipId,
    required ClipFilterState filter,
  }) {
    _filterDebounce?.cancel();
    _filterDebounce = Timer(const Duration(milliseconds: 120), () {
      unawaited(
        ref.read(editorActionProvider.notifier).updateClipFilterState(
              projectId: widget.projectId,
              clipId: clipId,
              filter: filter,
            ),
      );
    });
  }

  void _openText() {
    setState(() {
      _canvasDraft = null;
      _cropDraft = null;
      _audioOpen = false;
      _volumeOpen = false;
      _recordOpen = false;
      _stickerOpen = false;
      _textOpen = true;
      _textSelected = EditorTextAction.addText;
      _textStyleOpen = false;
      _textTransformOpen = false;
      _textAnimationOpen = false;
      _textTimelineTrimMode = false;
      _audioClipSubpanel = null;
    });
    ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(selectedOriginalAudioProvider(widget.projectId).notifier).state =
        false;
    ref.read(audioLanesExpandedProvider.notifier).state = false;
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.text;
  }

  void _openSticker() {
    setState(() {
      _canvasDraft = null;
      _cropDraft = null;
      _audioOpen = false;
      _volumeOpen = false;
      _recordOpen = false;
      _textOpen = false;
      _stickerOpen = true;
      _stickerSelected = EditorStickerAction.addSticker;
      _stickerTransformOpen = false;
      _stickerAnimationOpen = false;
      _stickerTimelineTrimMode = false;
      _stickerReplaceMode = false;
      _stickerBrowserOpen = true;
      _pipOpen = false;
      _audioClipSubpanel = null;
    });
    ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(selectedOriginalAudioProvider(widget.projectId).notifier).state =
        false;
    ref.read(audioLanesExpandedProvider.notifier).state = false;
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.sticker;
  }

  void _openPip() {
    setState(() {
      _canvasDraft = null;
      _cropDraft = null;
      _audioOpen = false;
      _volumeOpen = false;
      _recordOpen = false;
      _textOpen = false;
      _stickerOpen = false;
      _filterOpen = false;
      _effectOpen = false;
      _transitionOpen = false;
      _videoSpeedOpen = false;
      _pipOpen = true;
    });
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.pip;
  }

  void _openFilter(EditorProject project) {
    setState(() {
      _canvasDraft = null;
      _cropDraft = null;
      _audioOpen = false;
      _volumeOpen = false;
      _recordOpen = false;
      _textOpen = false;
      _stickerOpen = false;
      _pipOpen = false;
      _filterOpen = true;
      _effectOpen = false;
      _transitionOpen = false;
    });
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.filter;
    final clips = project.videoClips;
    final index = ref.read(selectedClipIndexProvider(widget.projectId));
    final clip = clips.isEmpty
        ? null
        : clips[index.clamp(0, clips.length - 1)];
    ref.read(draftClipFilterProvider.notifier).state =
        clip?.filter ?? const ClipFilterState();
    ref.read(draftPreviewLookProvider.notifier).state = null;
    ref.read(draftClipTintProvider.notifier).state = null;
  }

  void _openTransition(EditorProject project) {
    if (project.videoClips.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add at least two clips to use a transition'),
        ),
      );
      ref.read(selectedEditorToolProvider.notifier).state = null;
      return;
    }
    setState(() {
      _canvasDraft = null;
      _cropDraft = null;
      _audioOpen = false;
      _textOpen = false;
      _stickerOpen = false;
      _filterOpen = false;
      _effectOpen = false;
      _transitionOpen = true;
    });
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.transition;
  }

  void _onTextAction(EditorTextAction action, EditorProject project) async {
    setState(() {
      _textSelected = action;
    });

    if (action == EditorTextAction.addText) {
      final result = await showEditorTextInputDialog(
        context: context,
        title: 'Add Text',
      );
      if (!mounted) return;
      if (result?.confirmed == true && result!.text.isNotEmpty) {
        final playheadTimelineMs = _playheadTimelineMs(project);
        final success = await ref.read(editorActionProvider.notifier).addTextLayer(
          projectId: widget.projectId,
          text: result.text,
          timelineStartMs: playheadTimelineMs,
        );
        if (!mounted) return;
        if (success) {
          final updatedProject =
              await ref.read(editorProjectProvider(widget.projectId).future);
          if (!mounted) return;
          if (updatedProject.textLayers.isNotEmpty) {
            ref.read(selectedTextLayerIdProvider(widget.projectId).notifier).state =
                updatedProject.textLayers.last.id;
          }
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Text added to timeline')),
          );
        }
      }
    }

    if (action == EditorTextAction.style) {
      final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
      if (selectedId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select a text layer first')),
        );
        return;
      }
      setState(() {
        _textStyleOpen = true;
      });
    }

    if (action == EditorTextAction.transform) {
      final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
      if (selectedId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select a text layer first')),
        );
        return;
      }
      setState(() {
        _textTransformOpen = true;
      });
    }

    if (action == EditorTextAction.timeline) {
      final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
      if (selectedId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select a text layer first')),
        );
        return;
      }
      // Toggle timeline trim mode
      setState(() {
        _textTimelineTrimMode = !_textTimelineTrimMode;
      });
    }

    if (action == EditorTextAction.animation) {
      final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
      if (selectedId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select a text layer first')),
        );
        return;
      }
      setState(() {
        _textAnimationOpen = true;
      });
    }

    if (action == EditorTextAction.fonts) {
      final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
      if (selectedId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select a text layer first')),
        );
        return;
      }
      final family = await showEditorTextFontsSheet(context);
      if (!mounted || family == null) return;
      _updateTextStyle(fontFamily: family);
      return;
    }

    if (action == EditorTextAction.recentStyles) {
      final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
      if (selectedId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select a text layer first')),
        );
        return;
      }
      final recent = ref.read(recentTextStylesProvider);
      final snap = await showEditorRecentStylesSheet(context, recent: recent);
      if (!mounted || snap == null) return;
      _applyTextStyleSnapshot(snap);
      return;
    }

    if (action == EditorTextAction.templates) {
      final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
      if (selectedId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select a text layer first')),
        );
        return;
      }
      final snap = await showEditorTextTemplatesSheet(context);
      if (!mounted || snap == null) return;
      _applyTextStyleSnapshot(snap);
    }
  }

  void _applyTextStyleSnapshot(TextStyleSnapshot snap) {
    final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
    if (selectedId == null) return;
    final current = _resolveSelectedTextLayer(selectedId);
    if (current == null) return;
    _scheduleTextCommit(snap.applyTo(current));
  }

  Future<void> _editSelectedTextLayer() async {
    final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
    if (selectedId == null) return;

    final project = await ref.read(editorProjectProvider(widget.projectId).future);
    final layer = project.textLayers.cast<TextLayer?>().firstWhere(
      (l) => l?.id == selectedId,
      orElse: () => null,
    );
    if (layer == null) return;

    if (!mounted) return;
    final result = await showEditorTextInputDialog(
      context: context,
      title: 'Edit Text',
      initialText: layer.text,
    );
    if (!mounted) return;
    if (result?.confirmed == true && result!.text.isNotEmpty) {
      final updatedLayer = layer.copyWith(text: result.text);
      final success = await ref.read(editorActionProvider.notifier).updateTextLayerComplete(
        projectId: widget.projectId,
        layer: updatedLayer,
      );
      if (!mounted) return;
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Text updated')),
        );
      }
    }
  }

  Future<void> _deleteSelectedTextLayer() async {
    final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
    if (selectedId == null) return;

    final success = await ref.read(editorActionProvider.notifier).deleteTextLayer(
      projectId: widget.projectId,
      layerId: selectedId,
    );
    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Text deleted')),
      );
    }
  }

  Future<void> _deleteSelectedStickerLayer() async {
    final selectedId = ref.read(selectedStickerLayerIdProvider(widget.projectId));
    if (selectedId == null) return;

    final success = await ref.read(editorActionProvider.notifier).deleteStickerLayer(
      projectId: widget.projectId,
      layerId: selectedId,
    );
    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sticker deleted')),
      );
    }
  }

  Future<void> _duplicateSelectedStickerLayer() async {
    final selectedId = ref.read(selectedStickerLayerIdProvider(widget.projectId));
    if (selectedId == null) return;

    final success = await ref.read(editorActionProvider.notifier).duplicateStickerLayer(
      projectId: widget.projectId,
      layerId: selectedId,
    );
    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sticker duplicated')),
      );
    }
  }

  Future<void> _reorderSelectedSticker(OverlayOrderOp op) async {
    final selectedId = ref.read(selectedStickerLayerIdProvider(widget.projectId));
    if (selectedId == null) return;
    await ref.read(editorActionProvider.notifier).reorderOverlay(
          projectId: widget.projectId,
          overlayId: selectedId,
          op: op,
        );
  }

  Future<void> _reorderSelectedPip(OverlayOrderOp op) async {
    final selectedId = ref.read(selectedPipLayerIdProvider(widget.projectId));
    if (selectedId == null) return;
    await ref.read(editorActionProvider.notifier).reorderOverlay(
          projectId: widget.projectId,
          overlayId: selectedId,
          op: op,
        );
  }

  Future<void> _editSelectedStickerLayer() async {
    final selectedId = ref.read(selectedStickerLayerIdProvider(widget.projectId));
    if (selectedId == null) return;
    setState(() {
      _stickerReplaceMode = true;
      _stickerBrowserOpen = true;
      _stickerTransformOpen = false;
      _stickerSelected = EditorStickerAction.addSticker;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Pick a sticker to replace the selected one')),
    );
  }

  Future<void> _onStickerPicked(String stickerId) async {
    final playback = ref.read(editorPlaybackProvider);
    final timelineMs =
        playback.isReady ? playback.position.inMilliseconds : 0;

    if (_stickerReplaceMode) {
      final selectedId =
          ref.read(selectedStickerLayerIdProvider(widget.projectId));
      if (selectedId != null) {
        final ok = await ref
            .read(editorActionProvider.notifier)
            .replaceStickerLayerContent(
              projectId: widget.projectId,
              layerId: selectedId,
              stickerId: stickerId,
            );
        if (!mounted) return;
        setState(() {
          _stickerReplaceMode = false;
          _stickerBrowserOpen = false;
        });
        if (ok) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Sticker replaced')),
          );
        }
        return;
      }
    }

    await ref.read(editorActionProvider.notifier).addStickerLayer(
          projectId: widget.projectId,
          stickerId: stickerId,
          timelineStartMs: timelineMs,
        );
  }

  void _onStickerAction(EditorStickerAction action, EditorProject project) async {
    if (action == EditorStickerAction.timeline) {
      final selectedId =
          ref.read(selectedStickerLayerIdProvider(widget.projectId));
      if (selectedId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Pehle timeline/canvas pe sticker select karo, phir Timeline tap karo',
            ),
          ),
        );
        return;
      }
      final next = !_stickerTimelineTrimMode;
      setState(() {
        _stickerSelected = action;
        _stickerTimelineTrimMode = next;
        _stickerTransformOpen = false;
        _stickerAnimationOpen = false;
        _stickerBrowserOpen = false;
        _stickerReplaceMode = false;
      });
      ref.read(stickerAnimationDemoProvider.notifier).state = null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            next
                ? 'Trim ON — sticker ends pe handles se length chhota/bada karo'
                : 'Trim OFF — sticker ko drag karke move karo',
          ),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }

    if (action == EditorStickerAction.transform) {
      final selectedId =
          ref.read(selectedStickerLayerIdProvider(widget.projectId));
      if (selectedId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Pehle sticker select karo (preview ya timeline pe tap), phir Transform',
            ),
          ),
        );
        return;
      }
      setState(() {
        _stickerSelected = action;
        _stickerTransformOpen = true;
        _stickerAnimationOpen = false;
        _stickerBrowserOpen = false;
        _stickerReplaceMode = false;
      });
      ref.read(stickerAnimationDemoProvider.notifier).state = null;
      return;
    }

    if (action == EditorStickerAction.animation) {
      final selectedId =
          ref.read(selectedStickerLayerIdProvider(widget.projectId));
      if (selectedId == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Pehle sticker select karo, phir Animation',
            ),
          ),
        );
        return;
      }
      setState(() {
        _stickerSelected = action;
        _stickerAnimationOpen = true;
        _stickerTransformOpen = false;
        _stickerBrowserOpen = false;
        _stickerReplaceMode = false;
      });
      return;
    }

    // Add / Emoji / GIF → open library for that category
    setState(() {
      _stickerSelected = action;
      _stickerTransformOpen = false;
      _stickerAnimationOpen = false;
      _stickerBrowserOpen = true;
      _stickerReplaceMode = false;
    });
    ref.read(stickerAnimationDemoProvider.notifier).state = null;
  }

  void _updateStickerTransform({
    double? x,
    double? y,
    double? scale,
    int? rotation,
    double? opacity,
  }) {
    final selectedId =
        ref.read(selectedStickerLayerIdProvider(widget.projectId));
    if (selectedId == null) return;
    final project =
        ref.read(editorProjectProvider(widget.projectId)).asData?.value;
    if (project == null) return;
    final current = _stickerLayerById(project, selectedId);
    if (current == null) return;
    final updated = current.copyWith(
      x: x,
      y: y,
      scale: scale,
      rotation: rotation,
      opacity: opacity,
    );
    _previewStickerAppearance(updated);
    _stickerDebounce?.cancel();
    _stickerDebounce = Timer(const Duration(milliseconds: 120), () {
      if (!mounted) return;
      final live = ref.read(liveStickerTimelineLayerProvider) ?? updated;
      unawaited(_commitStickerAppearance(live));
    });
  }

  StickerLayer? _stickerLayerById(EditorProject project, String? selectedId) {
    if (selectedId == null) return null;
    final live = ref.read(liveStickerTimelineLayerProvider);
    if (live != null && live.id == selectedId) return live;
    for (final layer in project.stickerLayers) {
      if (layer.id == selectedId) return layer;
    }
    return null;
  }

  void _previewStickerAppearance(StickerLayer updated) {
    ref.read(liveStickerTimelineLayerProvider.notifier).state = updated;
  }

  Future<void> _commitStickerAppearance(StickerLayer updated) async {
    await ref.read(editorActionProvider.notifier).updateStickerLayer(
          projectId: widget.projectId,
          layer: updated,
        );
    final live = ref.read(liveStickerTimelineLayerProvider);
    if (live?.id == updated.id) {
      ref.read(liveStickerTimelineLayerProvider.notifier).state = null;
    }
  }

  Widget _stickerAnimationDock({required EditorProject project}) {
    final selectedId =
        ref.read(selectedStickerLayerIdProvider(widget.projectId));
    if (selectedId == null) {
      if (_stickerAnimationOpen) {
        _afterBuild(() {
          if (_stickerAnimationOpen) {
            setState(() => _stickerAnimationOpen = false);
          }
        });
      }
      return const SizedBox.shrink();
    }

    final live = ref.watch(liveStickerTimelineLayerProvider);
    final base = project.stickerLayers.cast<StickerLayer?>().firstWhere(
          (l) => l?.id == selectedId,
          orElse: () => null,
        );
    final layer = (live != null && live.id == selectedId) ? live : base;
    if (layer == null) {
      if (_stickerAnimationOpen) {
        _afterBuild(() {
          if (_stickerAnimationOpen) {
            setState(() => _stickerAnimationOpen = false);
          }
        });
      }
      return const SizedBox.shrink();
    }

    if (live == null || live.id != selectedId) {
      _afterBuild(() {
        if (!mounted) return;
        final current = ref.read(liveStickerTimelineLayerProvider);
        if (current?.id == selectedId) return;
        ref.read(liveStickerTimelineLayerProvider.notifier).state = layer;
      });
    }

    void discardDraft() {
      ref.read(stickerAnimationDemoProvider.notifier).state = null;
      final draft = ref.read(liveStickerTimelineLayerProvider);
      if (draft?.id == selectedId) {
        ref.read(liveStickerTimelineLayerProvider.notifier).state = null;
      }
      setState(() => _stickerAnimationOpen = false);
    }

    Future<void> applyDraft() async {
      final draft = ref.read(liveStickerTimelineLayerProvider) ?? layer;
      ref.read(stickerAnimationDemoProvider.notifier).state = null;
      await ref.read(editorActionProvider.notifier).updateStickerLayer(
            projectId: widget.projectId,
            layer: draft,
          );
      if (!mounted) return;
      ref.read(liveStickerTimelineLayerProvider.notifier).state = null;
      setState(() => _stickerAnimationOpen = false);
    }

    return Column(
      key: const ValueKey('sticker-animation-dock'),
      mainAxisSize: MainAxisSize.min,
      children: [
        EditorTextAnimationPanel(
          title: 'Sticker Animation',
          onConfirm: () => unawaited(applyDraft()),
          onBack: discardDraft,
          inAnimation: layer.inAnimation,
          inAnimationDurationMs: layer.inAnimationDurationMs,
          outAnimation: layer.outAnimation,
          outAnimationDurationMs: layer.outAnimationDurationMs,
          loopAnimation: layer.loopAnimation,
          loopAnimationDurationMs: layer.loopAnimationDurationMs,
          onInAnimationChange: (value) => _previewStickerAnimation(
            phase: 'in',
            inAnimation: value,
            clearAll: value == 'none',
          ),
          onInDurationChange: (value) => _previewStickerAnimation(
            phase: 'in',
            inAnimationDurationMs: value,
          ),
          onOutAnimationChange: (value) => _previewStickerAnimation(
            phase: 'out',
            outAnimation: value,
            clearAll: value == 'none',
          ),
          onOutDurationChange: (value) => _previewStickerAnimation(
            phase: 'out',
            outAnimationDurationMs: value,
          ),
          onLoopAnimationChange: (value) => _previewStickerAnimation(
            phase: 'loop',
            loopAnimation: value,
            clearAll: value == 'none',
          ),
          onLoopDurationChange: (value) => _previewStickerAnimation(
            phase: 'loop',
            loopAnimationDurationMs: value,
          ),
        ),
      ],
    );
  }

  void _previewStickerAnimation({
    required String phase,
    String? inAnimation,
    int? inAnimationDurationMs,
    String? outAnimation,
    int? outAnimationDurationMs,
    String? loopAnimation,
    int? loopAnimationDurationMs,
    bool clearAll = false,
  }) {
    final selectedId =
        ref.read(selectedStickerLayerIdProvider(widget.projectId));
    if (selectedId == null) return;

    final live = ref.read(liveStickerTimelineLayerProvider);
    StickerLayer? resolved =
        (live != null && live.id == selectedId) ? live : null;
    if (resolved == null) {
      final project =
          ref.read(editorProjectProvider(widget.projectId)).asData?.value;
      if (project != null) {
        for (final layer in project.stickerLayers) {
          if (layer.id == selectedId) {
            resolved = layer;
            break;
          }
        }
      }
    }
    if (resolved == null) return;

    final next = clearAll
        ? resolved.copyWith(
            inAnimation: 'none',
            outAnimation: 'none',
            loopAnimation: 'none',
          )
        : resolved.copyWith(
            inAnimation: inAnimation,
            inAnimationDurationMs: inAnimationDurationMs,
            outAnimation: outAnimation,
            outAnimationDurationMs: outAnimationDurationMs,
            loopAnimation: loopAnimation,
            loopAnimationDurationMs: loopAnimationDurationMs,
          );
    _previewStickerAppearance(next);

    if (clearAll) {
      ref.read(stickerAnimationDemoProvider.notifier).state = null;
      return;
    }

    final durationMs = switch (phase) {
      'out' => next.outAnimationDurationMs,
      'loop' => next.loopAnimationDurationMs,
      _ => next.inAnimationDurationMs,
    };
    final anim = switch (phase) {
      'out' => next.outAnimation,
      'loop' => next.loopAnimation,
      _ => next.inAnimation,
    };
    if (anim == 'none') {
      ref.read(stickerAnimationDemoProvider.notifier).state = null;
      return;
    }
    ref.read(stickerAnimationDemoProvider.notifier).state = LayerAnimationDemo(
      layerId: selectedId,
      phase: phase,
      startedAtMs: DateTime.now().millisecondsSinceEpoch,
      durationMs: durationMs.clamp(120, 5000),
    );
  }

  Future<void> _duplicateSelectedTextLayer() async {
    final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
    if (selectedId == null) return;

    final success = await ref.read(editorActionProvider.notifier).duplicateTextLayer(
      projectId: widget.projectId,
      layerId: selectedId,
    );
    if (!mounted) return;
    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Text duplicated')),
      );
    }
  }

  Widget _textStyleDock({required EditorProject project}) {
    final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
    if (selectedId == null) {
      if (_textStyleOpen) {
        _afterBuild(() {
          if (_textStyleOpen) setState(() => _textStyleOpen = false);
        });
      }
      return const SizedBox.shrink();
    }

    final live = ref.watch(liveTextLayerProvider);
    final base = project.textLayers.cast<TextLayer?>().firstWhere(
      (l) => l?.id == selectedId,
      orElse: () => null,
    );
    final layer = (live != null && live.id == selectedId) ? live : base;
    if (layer == null) {
      if (_textStyleOpen) {
        _afterBuild(() {
          if (_textStyleOpen) setState(() => _textStyleOpen = false);
        });
      }
      return const SizedBox.shrink();
    }

    void onBack() {
      setState(() => _textStyleOpen = false);
    }

    return Column(
      key: const ValueKey('text-style-dock'),
      mainAxisSize: MainAxisSize.min,
      children: [
        EditorTextStylePanel(
          layer: layer,
          onConfirm: onBack,
          onBack: onBack,
          onFontFamily: (value) => _updateTextStyle(fontFamily: value),
          onFontSize: (value) => _updateTextStyle(fontSize: value),
          onBold: (value) => _updateTextStyle(bold: value),
          onItalic: (value) => _updateTextStyle(italic: value),
          onUnderline: (value) => _updateTextStyle(underline: value),
          onColor: (value) => _updateTextStyle(color: value),
          onBackgroundColor: (value) => _updateTextStyle(backgroundColor: value),
          onOpacity: (value) => _updateTextStyle(opacity: value),
          onStrokeColor: (value) => _updateTextStyle(strokeColor: value),
          onStrokeWidth: (value) => _updateTextStyle(strokeWidth: value),
          onShadowEnabled: (value) => _updateTextStyle(shadowEnabled: value),
          onShadowColor: (value) => _updateTextStyle(shadowColor: value),
          onShadowOpacity: (value) => _updateTextStyle(shadowOpacity: value),
          onShadowBlur: (value) => _updateTextStyle(shadowBlur: value),
          onAlignment: (value) => _updateTextStyle(alignment: value),
        ),
      ],
    );
  }

  Widget _textTransformDock({required EditorProject project}) {
    final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
    if (selectedId == null) {
      if (_textTransformOpen) {
        _afterBuild(() {
          if (_textTransformOpen) {
            setState(() => _textTransformOpen = false);
          }
        });
      }
      return const SizedBox.shrink();
    }

    final live = ref.watch(liveTextLayerProvider);
    final base = project.textLayers.cast<TextLayer?>().firstWhere(
      (l) => l?.id == selectedId,
      orElse: () => null,
    );
    final layer = (live != null && live.id == selectedId) ? live : base;
    if (layer == null) {
      if (_textTransformOpen) {
        _afterBuild(() {
          if (_textTransformOpen) {
            setState(() => _textTransformOpen = false);
          }
        });
      }
      return const SizedBox.shrink();
    }

    void onBack() {
      setState(() => _textTransformOpen = false);
    }

    return Column(
      key: const ValueKey('text-transform-dock'),
      mainAxisSize: MainAxisSize.min,
      children: [
        EditorTextTransformPanel(
          layer: layer,
          onConfirm: onBack,
          onBack: onBack,
          onX: (value) => _updateTextTransform(x: value),
          onY: (value) => _updateTextTransform(y: value),
          onScale: (value) => _updateTextTransform(scale: value),
          onRotation: (value) => _updateTextTransform(rotation: value),
          onOpacity: (value) => _updateTextTransform(opacity: value),
        ),
      ],
    );
  }

  Widget _textAnimationDock({required EditorProject project}) {
    final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
    if (selectedId == null) {
      if (_textAnimationOpen) {
        _afterBuild(() {
          if (_textAnimationOpen) {
            setState(() => _textAnimationOpen = false);
          }
        });
      }
      return const SizedBox.shrink();
    }

    final live = ref.watch(liveTextLayerProvider);
    final base = project.textLayers.cast<TextLayer?>().firstWhere(
      (l) => l?.id == selectedId,
      orElse: () => null,
    );
    final layer = (live != null && live.id == selectedId) ? live : base;
    if (layer == null) {
      if (_textAnimationOpen) {
        _afterBuild(() {
          if (_textAnimationOpen) {
            setState(() => _textAnimationOpen = false);
          }
        });
      }
      return const SizedBox.shrink();
    }

    // Seed a draft so preview edits stay on liveTextLayer until ✓.
    if (live == null || live.id != selectedId) {
      _afterBuild(() {
        if (!mounted) return;
        final current = ref.read(liveTextLayerProvider);
        if (current?.id == selectedId) return;
        ref.read(liveTextLayerProvider.notifier).state = layer;
      });
    }

    void discardDraft() {
      ref.read(textAnimationDemoProvider.notifier).state = null;
      final draft = ref.read(liveTextLayerProvider);
      if (draft?.id == selectedId) {
        ref.read(liveTextLayerProvider.notifier).state = null;
      }
      setState(() => _textAnimationOpen = false);
    }

    Future<void> applyDraft() async {
      final draft = ref.read(liveTextLayerProvider) ?? layer;
      ref.read(textAnimationDemoProvider.notifier).state = null;
      await ref.read(editorActionProvider.notifier).updateTextLayerComplete(
            projectId: widget.projectId,
            layer: draft,
          );
      if (!mounted) return;
      ref.read(liveTextLayerProvider.notifier).state = null;
      setState(() => _textAnimationOpen = false);
    }

    return Column(
      key: const ValueKey('text-animation-dock'),
      mainAxisSize: MainAxisSize.min,
      children: [
        EditorTextAnimationPanel(
          onConfirm: () => unawaited(applyDraft()),
          onBack: discardDraft,
          inAnimation: layer.inAnimation,
          inAnimationDurationMs: layer.inAnimationDurationMs,
          outAnimation: layer.outAnimation,
          outAnimationDurationMs: layer.outAnimationDurationMs,
          loopAnimation: layer.loopAnimation,
          loopAnimationDurationMs: layer.loopAnimationDurationMs,
          onInAnimationChange: (value) => _previewTextAnimation(
            phase: 'in',
            inAnimation: value,
            clearAll: value == 'none',
          ),
          onInDurationChange: (value) => _previewTextAnimation(
            phase: 'in',
            inAnimationDurationMs: value,
          ),
          onOutAnimationChange: (value) => _previewTextAnimation(
            phase: 'out',
            outAnimation: value,
            clearAll: value == 'none',
          ),
          onOutDurationChange: (value) => _previewTextAnimation(
            phase: 'out',
            outAnimationDurationMs: value,
          ),
          onLoopAnimationChange: (value) => _previewTextAnimation(
            phase: 'loop',
            loopAnimation: value,
            clearAll: value == 'none',
          ),
          onLoopDurationChange: (value) => _previewTextAnimation(
            phase: 'loop',
            loopAnimationDurationMs: value,
          ),
        ),
      ],
    );
  }

  void _previewTextAnimation({
    required String phase,
    String? inAnimation,
    int? inAnimationDurationMs,
    String? outAnimation,
    int? outAnimationDurationMs,
    String? loopAnimation,
    int? loopAnimationDurationMs,
    bool clearAll = false,
  }) {
    final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
    if (selectedId == null) return;
    final current = _resolveSelectedTextLayer(selectedId);
    if (current == null) return;

    final next = clearAll
        ? current.copyWith(
            inAnimation: 'none',
            outAnimation: 'none',
            loopAnimation: 'none',
          )
        : current.copyWith(
            inAnimation: inAnimation,
            inAnimationDurationMs: inAnimationDurationMs,
            outAnimation: outAnimation,
            outAnimationDurationMs: outAnimationDurationMs,
            loopAnimation: loopAnimation,
            loopAnimationDurationMs: loopAnimationDurationMs,
          );
    _previewTextLayer(next);

    if (clearAll) {
      ref.read(textAnimationDemoProvider.notifier).state = null;
      return;
    }

    final durationMs = switch (phase) {
      'out' => next.outAnimationDurationMs,
      'loop' => next.loopAnimationDurationMs,
      _ => next.inAnimationDurationMs,
    };
    final anim = switch (phase) {
      'out' => next.outAnimation,
      'loop' => next.loopAnimation,
      _ => next.inAnimation,
    };
    if (anim == 'none') {
      ref.read(textAnimationDemoProvider.notifier).state = null;
      return;
    }
    ref.read(textAnimationDemoProvider.notifier).state = LayerAnimationDemo(
      layerId: selectedId,
      phase: phase,
      startedAtMs: DateTime.now().millisecondsSinceEpoch,
      durationMs: durationMs.clamp(120, 5000),
    );
  }

  TextLayer? _resolveSelectedTextLayer(String layerId) {
    final live = ref.read(liveTextLayerProvider);
    if (live != null && live.id == layerId) return live;
    final project =
        ref.read(editorProjectProvider(widget.projectId)).asData?.value;
    if (project == null) return null;
    for (final layer in project.textLayers) {
      if (layer.id == layerId) return layer;
    }
    return null;
  }

  void _previewTextLayer(TextLayer updated) {
    ref.read(liveTextLayerProvider.notifier).state = updated;
  }

  void _scheduleTextCommit(TextLayer updated) {
    _previewTextLayer(updated);
    _textDebounce?.cancel();
    _textDebounce = Timer(const Duration(milliseconds: 120), () async {
      if (!mounted) return;
      final latest = ref.read(liveTextLayerProvider) ?? updated;
      await ref.read(editorActionProvider.notifier).updateTextLayerComplete(
            projectId: widget.projectId,
            layer: latest,
          );
      if (!mounted) return;
      ref
          .read(recentTextStylesProvider.notifier)
          .remember(TextStyleSnapshot.fromLayer(latest));
      final live = ref.read(liveTextLayerProvider);
      if (live?.id == latest.id) {
        ref.read(liveTextLayerProvider.notifier).state = null;
      }
    });
  }

  void _updateTextTransform({
    double? x,
    double? y,
    double? scale,
    int? rotation,
    double? opacity,
  }) {
    final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
    if (selectedId == null) return;
    final current = _resolveSelectedTextLayer(selectedId);
    if (current == null) return;

    _scheduleTextCommit(
      current.copyWith(
        x: x,
        y: y,
        scale: scale,
        rotation: rotation,
        opacity: opacity,
      ),
    );
  }

  void _updateTextStyle({
    String? fontFamily,
    int? fontSize,
    bool? bold,
    bool? italic,
    bool? underline,
    String? color,
    String? backgroundColor,
    double? opacity,
    String? strokeColor,
    int? strokeWidth,
    bool? shadowEnabled,
    String? shadowColor,
    double? shadowOpacity,
    int? shadowBlur,
    String? alignment,
  }) {
    final selectedId = ref.read(selectedTextLayerIdProvider(widget.projectId));
    if (selectedId == null) return;
    final current = _resolveSelectedTextLayer(selectedId);
    if (current == null) return;

    // Alignment is screen-relative: snap X so left/center/right match the canvas.
    final snapX = alignment == null
        ? null
        : switch (alignment) {
            'left' => -0.82,
            'right' => 0.82,
            _ => 0.0,
          };

    _scheduleTextCommit(
      current.copyWith(
        fontFamily: fontFamily,
        fontSize: fontSize,
        bold: bold,
        italic: italic,
        underline: underline,
        color: color,
        backgroundColor: backgroundColor,
        opacity: opacity,
        strokeColor: strokeColor,
        strokeWidth: strokeWidth,
        shadowEnabled: shadowEnabled,
        shadowColor: shadowColor,
        shadowOpacity: shadowOpacity,
        shadowBlur: shadowBlur,
        alignment: alignment,
        x: snapX,
      ),
    );
  }

  Widget _audioClipDock({
    required EditorProject project,
    required AudioTrack track,
    required bool isImporting,
  }) {
    final actions = ref.read(editorActionProvider.notifier);
    
    void onBack() {
      setState(() => _audioClipSubpanel = null);
    }
    
    final Widget panel = switch (_audioClipSubpanel) {
      EditorAudioClipAction.volume => EditorAudioClipVolumePanel(
          track: track,
          onConfirm: _deselectAudioClip,
          onBack: onBack,
          onVolumePreview: (v) {
            _previewTrackVolume(track.id, v);
            _scheduleTrackVolumeSave(track.id, v);
          },
          onVolumeCommit: (v) => _commitTrackVolume(track.id, v),
          onToggleMute: () {
            unawaited(
              actions.updateAudioTrack(
                projectId: widget.projectId,
                trackId: track.id,
                muted: !track.muted,
              ),
            );
          },
          onDenoise: (enabled) {
            unawaited(
              actions.updateAudioTrack(
                projectId: widget.projectId,
                trackId: track.id,
                denoise: enabled,
              ),
            );
          },
          onLoop: (enabled) {
            unawaited(
              actions.updateAudioTrack(
                projectId: widget.projectId,
                trackId: track.id,
                loop: enabled,
              ),
            );
          },
        ),
      EditorAudioClipAction.trim => EditorAudioClipTrimPanel(
          track: track,
          onConfirm: _deselectAudioClip,
          onBack: onBack,
        ),
      EditorAudioClipAction.fade => EditorAudioClipFadePanel(
          track: track,
          onConfirm: _deselectAudioClip,
          onBack: onBack,
          onFadeInPreview: (v) {
            _scheduleMixUpdate(() {
              unawaited(
                actions.updateAudioTrack(
                  projectId: widget.projectId,
                  trackId: track.id,
                  fadeInMs: v,
                ),
              );
            });
          },
          onFadeInCommit: (v) {
            _mixDebounce?.cancel();
            unawaited(
              actions.updateAudioTrack(
                projectId: widget.projectId,
                trackId: track.id,
                fadeInMs: v,
              ),
            );
          },
          onFadeOutPreview: (v) {
            _scheduleMixUpdate(() {
              unawaited(
                actions.updateAudioTrack(
                  projectId: widget.projectId,
                  trackId: track.id,
                  fadeOutMs: v,
                ),
              );
            });
          },
          onFadeOutCommit: (v) {
            _mixDebounce?.cancel();
            unawaited(
              actions.updateAudioTrack(
                projectId: widget.projectId,
                trackId: track.id,
                fadeOutMs: v,
              ),
            );
          },
        ),
      EditorAudioClipAction.speed => EditorAudioClipSpeedPanel(
          speed: track.speed,
          onConfirm: _deselectAudioClip,
          onBack: onBack,
          onSpeed: (v) {
            unawaited(
              actions.updateAudioTrack(
                projectId: widget.projectId,
                trackId: track.id,
                speed: v,
              ),
            );
          },
        ),
      EditorAudioClipAction.tone => EditorAudioClipTonePanel(
          track: track,
          onConfirm: _deselectAudioClip,
          onBack: onBack,
          onPitchPreview: (v) {
            _scheduleMixUpdate(() {
              unawaited(
                actions.updateAudioTrack(
                  projectId: widget.projectId,
                  trackId: track.id,
                  pitchSemitones: v,
                ),
              );
            });
          },
          onPitchCommit: (v) {
            _mixDebounce?.cancel();
            unawaited(
              actions.updateAudioTrack(
                projectId: widget.projectId,
                trackId: track.id,
                pitchSemitones: v,
              ),
            );
          },
          onBassPreview: (v) {
            _scheduleMixUpdate(() {
              unawaited(
                actions.updateAudioTrack(
                  projectId: widget.projectId,
                  trackId: track.id,
                  bassBoost: v,
                ),
              );
            });
          },
          onBassCommit: (v) {
            _mixDebounce?.cancel();
            unawaited(
              actions.updateAudioTrack(
                projectId: widget.projectId,
                trackId: track.id,
                bassBoost: v,
              ),
            );
          },
        ),
      _ => EditorAudioClipPanel(
          onConfirm: _deselectAudioClip,
          selected: _audioClipSubpanel,
          onAction: (action) => _onAudioClipAction(
            action: action,
            track: track,
            project: project,
          ),
        ),
    };

    return Column(
      key: const ValueKey('audio-clip-dock'),
      mainAxisSize: MainAxisSize.min,
      children: [
        panel,
        EditorTimelineDock(
          projectId: project.id,
          clips: project.videoClips,
          audioTracks: project.audioTracks,
          textLayers: project.textLayers,
          stickerLayers: project.stickerLayers,
          isAdding: isImporting,
          onAddMedia: _importVideos,
          onSelectOriginalAudio: _onSelectOriginalAudio,
          onVideoClipTap: _onVideoClipTap,
          showAudioLanes: true,
          audioTrimMode: _audioClipSubpanel == EditorAudioClipAction.trim,
          textTrimMode: false,
        ),
      ],
    );
  }

  String _toolLabel(EditorTool tool) {
    return switch (tool) {
      EditorTool.edit => 'Crop',
      EditorTool.canvas => 'Canvas',
      EditorTool.audio => 'Audio',
      EditorTool.sticker => 'Sticker',
      EditorTool.text => 'Text',
      EditorTool.effect => 'Effect',
      EditorTool.filter => 'Filter',
      EditorTool.pip => 'PIP',
      EditorTool.speed => 'Speed',
      EditorTool.transition => 'Transition',
      EditorTool.ai => 'AI',
      EditorTool.more => 'More',
    };
  }

  void _onPreviewScaleStart({required bool canvas}) {
    if (canvas) {
      _pinchBaseScale = (_canvasDraft?.contentScale ?? 0).toDouble();
    } else {
      _pinchBaseScale = (_cropDraft?.zoom ?? 0).toDouble();
    }
  }

  void _onPreviewScaleUpdate(
    ScaleUpdateDetails details, {
    required bool canvas,
  }) {
    if (canvas) {
      final draft = _canvasDraft;
      if (draft == null) return;

      // Pinch → size; one-finger drag → pan video inside canvas.
      final isPinch =
          details.pointerCount >= 2 || (details.scale - 1.0).abs() > 0.02;
      if (isPinch) {
        final next = (_pinchBaseScale + (details.scale - 1.0) * 40)
            .round()
            .clamp(-50, 50);
        if (next == draft.contentScale) return;
        setState(() => _canvasDraft = draft.copyWith(contentScale: next));
        return;
      }

      final dx = details.focalPointDelta.dx / 140;
      final dy = details.focalPointDelta.dy / 140;
      if (dx == 0 && dy == 0) return;
      setState(() {
        _canvasDraft = draft.copyWith(
          contentOffsetX: draft.contentOffsetX + dx,
          contentOffsetY: draft.contentOffsetY + dy,
        );
      });
      return;
    }

    if (details.pointerCount < 2) {
      final draft = _cropDraft;
      if (draft == null) return;
      setState(() {
        _cropDraft = draft.copyWith(
          offsetX: draft.offsetX + details.focalPointDelta.dx / 120,
          offsetY: draft.offsetY + details.focalPointDelta.dy / 120,
        );
      });
      return;
    }

    final next = (_pinchBaseScale + (details.scale - 1.0) * 40)
        .round()
        .clamp(-50, 50);
    final draft = _cropDraft;
    if (draft == null || next == draft.zoom) return;
    setState(() => _cropDraft = draft.copyWith(zoom: next));
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final projectAsync = ref.watch(editorProjectProvider(widget.projectId));
    final editorAction = ref.watch(editorActionProvider);
    final isImporting = editorAction.isLoading;
    final selectedTool = ref.watch(selectedEditorToolProvider);
    final canvasMode =
        selectedTool == EditorTool.canvas && _canvasDraft != null;
    final cropMode = selectedTool == EditorTool.edit && _cropDraft != null;
    final audioMode = selectedTool == EditorTool.audio && _audioOpen;
    final volumeMode = audioMode && _volumeOpen;
    final recordMode = audioMode && _recordOpen;
    final extractMode = audioMode && _extractOpen;
    final textMode = selectedTool == EditorTool.text && _textOpen;
    final stickerMode = selectedTool == EditorTool.sticker && _stickerOpen;
    final pipMode = selectedTool == EditorTool.pip && _pipOpen;
    final filterMode = selectedTool == EditorTool.filter && _filterOpen;
    final effectMode = selectedTool == EditorTool.effect && _effectOpen;
    final transitionMode =
        selectedTool == EditorTool.transition && _transitionOpen;
    final speedMode = selectedTool == EditorTool.speed && _videoSpeedOpen;
    final toolMode = canvasMode ||
        cropMode ||
        audioMode ||
        textMode ||
        stickerMode ||
        pipMode ||
        filterMode ||
        effectMode ||
        transitionMode ||
        speedMode;
    final gestureMode = canvasMode || cropMode;

    ref.listen<String?>(selectedTextLayerIdProvider(widget.projectId),
        (prev, next) {
      if (next == null || next == prev) return;
      _afterBuild(() {
        if (!mounted) return;
        // Clear audio so audioClipMode does not outrank the text dock.
        ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
            null;
        ref
            .read(selectedOriginalAudioProvider(widget.projectId).notifier)
            .state = false;
        ref.read(audioLanesExpandedProvider.notifier).state = false;
        if (_textOpen && _textStyleOpen) return;
        setState(() {
          _textOpen = true;
          _textStyleOpen = true;
          _textTransformOpen = false;
          _textAnimationOpen = false;
          _stickerOpen = false;
          _pipOpen = false;
          _audioOpen = false;
          _volumeOpen = false;
          _audioClipSubpanel = null;
          _canvasDraft = null;
        });
        ref.read(selectedEditorToolProvider.notifier).state = EditorTool.text;
      });
    });

    ref.listen<String?>(selectedPipLayerIdProvider(widget.projectId),
        (prev, next) {
      if (next == null || next == prev) return;
      _afterBuild(() {
        if (!mounted) return;
        setState(() {
          _pipOpen = true;
          _canvasDraft = null;
          _cropDraft = null;
          _audioOpen = false;
          _volumeOpen = false;
          _recordOpen = false;
          _extractOpen = false;
          _textOpen = false;
          _stickerOpen = false;
          _filterOpen = false;
          _effectOpen = false;
          _transitionOpen = false;
          _videoSpeedOpen = false;
          _videoClipActionsOpen = false;
          _videoClipSubpanel = null;
          _audioClipSubpanel = null;
        });
        ref.read(selectedEditorToolProvider.notifier).state = EditorTool.pip;
        ref.read(selectedTextLayerIdProvider(widget.projectId).notifier).state =
            null;
        ref
            .read(selectedStickerLayerIdProvider(widget.projectId).notifier)
            .state = null;
        ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
            null;
      });
    });

    return Scaffold(
      backgroundColor: home.pageBackgroundGradientEnd,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: EditorHomeBackground()),
          projectAsync.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => const LoadingIndicator(),
        error: (error, _) {
          final failure = error is FailureException
              ? error.toFailure<EditorProject>()
              : Failure<EditorProject>(
                  message: error.toString(),
                  code: 'UNKNOWN',
                );
          return ErrorStateWidget<EditorProject>(
            failure: failure,
            onRetry: () =>
                ref.invalidate(editorProjectProvider(widget.projectId)),
          );
        },
        data: (project) {
          final clips = project.videoClips;
          final selectedIndex =
              ref.watch(selectedClipIndexProvider(project.id));
          final safeIndex =
              clips.isEmpty ? 0 : selectedIndex.clamp(0, clips.length - 1);

          if (clips.isNotEmpty && safeIndex != selectedIndex) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              ref.read(selectedClipIndexProvider(project.id).notifier).state =
                  safeIndex;
            });
          }

          final selectedAudioId =
              ref.watch(selectedAudioTrackIdProvider(project.id));
          AudioTrack? selectedAudio;
          if (selectedAudioId != null) {
            for (final track in project.audioTracks) {
              if (track.id == selectedAudioId) {
                selectedAudio = track;
                break;
              }
            }
          }
          final audioClipMode = selectedAudio != null;

          ref.listen<int>(selectedClipIndexProvider(project.id), (prev, next) {
            if (!_filterOpen || prev == null || prev == next || clips.isEmpty) {
              return;
            }
            final draft = ref.read(draftClipFilterProvider);
            if (draft != null) {
              final prevClip = clips[prev.clamp(0, clips.length - 1)];
              unawaited(
                ref.read(editorActionProvider.notifier).updateClipFilterState(
                      projectId: widget.projectId,
                      clipId: prevClip.id,
                      filter: draft,
                    ),
              );
            }
            final nextClip = clips[next.clamp(0, clips.length - 1)];
            ref.read(draftClipFilterProvider.notifier).state = nextClip.filter;
          });

          return EditorMusicPlaybackBinder(
            project: project,
            child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxDockHeight = textMode
                    ? (constraints.maxHeight * 0.55).clamp(260.0, 440.0)
                    : (constraints.maxHeight * 0.38).clamp(168.0, 280.0);
                return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                EditorTopBar(
                  projectName: project.name,
                  canExport: clips.isNotEmpty,
                  onBack: () => context.pop(),
                  onExport: () => showEditorExportSheet(
                    context: context,
                    ref: ref,
                    project: project,
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Builder(
                          builder: (context) {
                            final frame = EditorCanvasFrame(
                              project: project,
                              canvasOverride: _canvasDraft,
                              showPinchHint: canvasMode,
                              showFrameBorder: canvasMode,
                              child: clips.isEmpty
                                  ? _EmptyPreview(onImport: _importVideos)
                                  : EditorVideoPreview(
                                      key: _previewKey,
                                      project: project,
                                      clip: clips[safeIndex],
                                      nextClip: safeIndex < clips.length - 1
                                          ? clips[safeIndex + 1]
                                          : null,
                                      cropOverride: _cropDraft,
                                      ignoreClipCrop: canvasMode,
                                    ),
                            );
                            // Only claim scale gestures in canvas/crop mode so
                            // sticker/text/PIP drag is not blocked.
                            if (!gestureMode) return frame;
                            return GestureDetector(
                              onScaleStart: (_) =>
                                  _onPreviewScaleStart(canvas: canvasMode),
                              onScaleUpdate: (d) => _onPreviewScaleUpdate(
                                d,
                                canvas: canvasMode,
                              ),
                              child: frame,
                            );
                          },
                        ),
                        if (toolMode && clips.isNotEmpty)
                          const EditorPreviewPlayButton(),
                      ],
                    ),
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxDockHeight),
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: AnimatedSwitcher(
                  duration: AppConstants.mediumAnimation,
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) {
                    final offset = Tween<Offset>(
                      begin: const Offset(0, 0.1),
                      end: Offset.zero,
                    ).animate(animation);
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(position: offset, child: child),
                    );
                  },
                  child: audioClipMode && selectedAudio != null
                      ? _audioClipDock(
                          project: project,
                          track: selectedAudio,
                          isImporting: isImporting,
                        )
                      : _videoClipActionsOpen && clips.isNotEmpty
                      ? _videoClipDock(
                          project: project,
                          isImporting: isImporting,
                        )
                      : canvasMode && _canvasDraft != null
                      ? EditorCanvasPanel(
                          key: const ValueKey('canvas-panel'),
                          draft: _canvasDraft!,
                          onChanged: (next) =>
                              setState(() => _canvasDraft = next),
                          onConfirm: () => _confirmCanvas(project),
                        )
                      : audioMode
                          ? Column(
                              key: const ValueKey('audio-dock'),
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (volumeMode)
                                  EditorVolumePanel(
                                    originalMuted: project.originalAudioMuted,
                                    originalVolume: project.originalAudioVolume,
                                    originalDenoise:
                                        project.originalAudioDenoise,
                                    autoDuckMusic: project.autoDuckMusic,
                                    musicTrack: () {
                                      final selectedId = ref.watch(
                                        selectedAudioTrackIdProvider(
                                          project.id,
                                        ),
                                      );
                                      for (final track
                                          in project.audioTracks) {
                                        if (track.id == selectedId) {
                                          return track;
                                        }
                                      }
                                      return project.audioTracks.firstOrNull;
                                    }(),
                                    onConfirm: _clearToolDrafts,
                                    onBack: () =>
                                        setState(() => _volumeOpen = false),
                                    onToggleOriginalMute: () {
                                      unawaited(
                                        ref
                                            .read(
                                              editorActionProvider.notifier,
                                            )
                                            .updateOriginalAudio(
                                              projectId: widget.projectId,
                                              muted:
                                                  !project.originalAudioMuted,
                                            ),
                                      );
                                    },
                                    onOriginalVolumePreview: (v) {
                                      _previewOriginalVolume(v);
                                      _scheduleOriginalVolumeSave(v);
                                    },
                                    onOriginalVolumeCommit: _commitOriginalVolume,
                                    onMusicVolumePreview: (v) {
                                      final selectedId = ref.read(
                                        selectedAudioTrackIdProvider(
                                          project.id,
                                        ),
                                      );
                                      final track = project.audioTracks
                                              .where((t) => t.id == selectedId)
                                              .firstOrNull ??
                                          project.audioTracks.firstOrNull;
                                      if (track == null) return;
                                      _previewTrackVolume(track.id, v);
                                      _scheduleTrackVolumeSave(track.id, v);
                                    },
                                    onMusicVolumeCommit: (v) {
                                      final selectedId = ref.read(
                                        selectedAudioTrackIdProvider(
                                          project.id,
                                        ),
                                      );
                                      final track = project.audioTracks
                                              .where((t) => t.id == selectedId)
                                              .firstOrNull ??
                                          project.audioTracks.firstOrNull;
                                      if (track == null) return;
                                      _commitTrackVolume(track.id, v);
                                    },
                                    onDenoise: (enabled) {
                                      unawaited(
                                        ref
                                            .read(
                                              editorActionProvider.notifier,
                                            )
                                            .updateOriginalAudio(
                                              projectId: widget.projectId,
                                              denoise: enabled,
                                            ),
                                      );
                                    },
                                    onAutoDuck: (enabled) {
                                      unawaited(
                                        ref
                                            .read(
                                              editorActionProvider.notifier,
                                            )
                                            .updateOriginalAudio(
                                              projectId: widget.projectId,
                                              autoDuckMusic: enabled,
                                            ),
                                      );
                                    },
                                  )
                                else if (extractMode)
                                  EditorExtractAudioPanel(
                                    clips: clips,
                                    selectedClipId: clips.isEmpty
                                        ? null
                                        : clips[safeIndex].id,
                                    onSelectClip: (id) {
                                      final index =
                                          clips.indexWhere((c) => c.id == id);
                                      if (index < 0) return;
                                      ref
                                          .read(
                                            selectedClipIndexProvider(
                                              project.id,
                                            ).notifier,
                                          )
                                          .state = index;
                                    },
                                    extracting: _extracting,
                                    progress: _extractProgress,
                                    errorMessage: _extractError,
                                    onExtract: () {
                                      unawaited(_extractSelectedClip(project));
                                    },
                                    onConfirm: () =>
                                        setState(() => _extractOpen = false),
                                    onBack: () =>
                                        setState(() => _extractOpen = false),
                                  )
                                else if (recordMode)
                                  EditorAudioRecordPanel(
                                    onConfirm: () {
                                      ref
                                          .read(editorPlaybackProvider.notifier)
                                          .forceClearScrub();
                                      setState(() => _recordOpen = false);
                                    },
                                    onBack: () {
                                      ref
                                          .read(editorPlaybackProvider.notifier)
                                          .forceClearScrub();
                                      setState(() => _recordOpen = false);
                                    },
                                    onElapsed: (elapsed) {
                                      unawaited(
                                        ref
                                            .read(
                                                editorPlaybackProvider.notifier)
                                            .seekPlayheadToTimelineMs(
                                              clips: project.videoClips,
                                              timelineMs:
                                                  _recordOriginTimelineMs +
                                                      elapsed,
                                            ),
                                      );
                                    },
                                    onSave: (path, durationMs) async {
                                      return ref
                                          .read(editorActionProvider.notifier)
                                          .addRecordedAudio(
                                            projectId: widget.projectId,
                                            recordedPath: path,
                                            timelineStartMs:
                                                _recordOriginTimelineMs,
                                            fallbackDurationMs: durationMs,
                                          );
                                    },
                                  )
                                else
                                  EditorAudioPanel(
                                    onConfirm: _clearToolDrafts,
                                    onAction: (action) => _onAudioAction(action),
                                    selected: _audioSelected,
                                    busy: isImporting || _extracting,
                                  ),
                                EditorTimelineDock(
                                  projectId: project.id,
                                  clips: clips,
                                  audioTracks: project.audioTracks,
                                  textLayers: project.textLayers,
                                  stickerLayers: project.stickerLayers,
                                  isAdding: isImporting,
                                  onAddMedia: _importVideos,
                                  onSelectOriginalAudio: _onSelectOriginalAudio,
                                  onVideoClipTap: _onVideoClipTap,
                                  showAudioLanes: true,
                                  textTrimMode: false,
                                ),
                              ],
                            )
                          : stickerMode
                              ? Column(
                                  key: const ValueKey('sticker-dock'),
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // Options strip first; browser / transform details below.
                                    Builder(
                                      builder: (context) {
                                        final selectedStickerId = ref.watch(
                                          selectedStickerLayerIdProvider(
                                            project.id,
                                          ),
                                        );
                                        final liveSticker = ref.watch(
                                          liveStickerTimelineLayerProvider,
                                        );
                                        final selectedLayer =
                                            (liveSticker != null &&
                                                    liveSticker.id ==
                                                        selectedStickerId)
                                                ? liveSticker
                                                : _stickerLayerById(
                                                    project,
                                                    selectedStickerId,
                                                  );
                                        final subpanelOpen =
                                            _stickerBrowserOpen ||
                                                _stickerTransformOpen ||
                                                _stickerAnimationOpen;
                                        return EditorStickerControls(
                                          onConfirm: _clearToolDrafts,
                                          onAction: (action) =>
                                              _onStickerAction(action, project),
                                          selected: _stickerSelected,
                                          timelineTrimMode:
                                              _stickerTimelineTrimMode,
                                          compact: subpanelOpen,
                                          selectedStickerLayerId:
                                              selectedStickerId,
                                          selectedLayer: subpanelOpen
                                              ? null
                                              : selectedLayer,
                                          onOpacityChanged: (value) {
                                            final layer = _stickerLayerById(
                                              project,
                                              selectedStickerId,
                                            );
                                            if (layer == null) return;
                                            _previewStickerAppearance(
                                              layer.copyWith(opacity: value),
                                            );
                                          },
                                          onOpacityChangeEnd: (value) {
                                            final layer = _stickerLayerById(
                                              project,
                                              selectedStickerId,
                                            );
                                            if (layer == null) return;
                                            _commitStickerAppearance(
                                              layer.copyWith(opacity: value),
                                            );
                                          },
                                          onBlendMode: (mode) {
                                            final layer = _stickerLayerById(
                                              project,
                                              selectedStickerId,
                                            );
                                            if (layer == null) return;
                                            final updated =
                                                layer.copyWith(blendMode: mode);
                                            _previewStickerAppearance(updated);
                                            _commitStickerAppearance(updated);
                                          },
                                          onEditSticker:
                                              selectedStickerId != null
                                                  ? _editSelectedStickerLayer
                                                  : null,
                                          onDeleteSticker:
                                              selectedStickerId != null
                                                  ? _deleteSelectedStickerLayer
                                                  : null,
                                          onDuplicateSticker:
                                              selectedStickerId != null
                                                  ? _duplicateSelectedStickerLayer
                                                  : null,
                                          onBringToFront:
                                              selectedStickerId != null
                                                  ? () =>
                                                      _reorderSelectedSticker(
                                                        OverlayOrderOp
                                                            .bringToFront,
                                                      )
                                                  : null,
                                          onBringForward:
                                              selectedStickerId != null
                                                  ? () =>
                                                      _reorderSelectedSticker(
                                                        OverlayOrderOp
                                                            .bringForward,
                                                      )
                                                  : null,
                                          onSendBackward:
                                              selectedStickerId != null
                                                  ? () =>
                                                      _reorderSelectedSticker(
                                                        OverlayOrderOp
                                                            .sendBackward,
                                                      )
                                                  : null,
                                          onSendToBack: selectedStickerId !=
                                                  null
                                              ? () => _reorderSelectedSticker(
                                                    OverlayOrderOp.sendToBack,
                                                  )
                                              : null,
                                        );
                                      },
                                    ),
                                    if (_stickerAnimationOpen)
                                      _stickerAnimationDock(project: project)
                                    else if (_stickerTransformOpen)
                                      Builder(
                                        builder: (context) {
                                          final selectedStickerId = ref.watch(
                                            selectedStickerLayerIdProvider(
                                              project.id,
                                            ),
                                          );
                                          final liveSticker = ref.watch(
                                            liveStickerTimelineLayerProvider,
                                          );
                                          final selectedLayer =
                                              (liveSticker != null &&
                                                      liveSticker.id ==
                                                          selectedStickerId)
                                                  ? liveSticker
                                                  : _stickerLayerById(
                                                      project,
                                                      selectedStickerId,
                                                    );
                                          if (selectedLayer == null) {
                                            _afterBuild(() {
                                              if (_stickerTransformOpen) {
                                                setState(() =>
                                                    _stickerTransformOpen =
                                                        false);
                                              }
                                            });
                                            return const SizedBox.shrink();
                                          }
                                          return EditorStickerTransformPanel(
                                            layer: selectedLayer,
                                            onConfirm: () {
                                              setState(() =>
                                                  _stickerTransformOpen =
                                                      false);
                                            },
                                            onBack: () {
                                              setState(() =>
                                                  _stickerTransformOpen =
                                                      false);
                                            },
                                            onX: (v) =>
                                                _updateStickerTransform(x: v),
                                            onY: (v) =>
                                                _updateStickerTransform(y: v),
                                            onScale: (v) =>
                                                _updateStickerTransform(
                                              scale: v,
                                            ),
                                            onRotation: (v) =>
                                                _updateStickerTransform(
                                              rotation: v,
                                            ),
                                            onOpacity: (v) =>
                                                _updateStickerTransform(
                                              opacity: v,
                                            ),
                                          );
                                        },
                                      )
                                    else if (_stickerBrowserOpen)
                                      EditorStickerPanel(
                                        key: ValueKey(
                                          'sticker-browser-$_stickerSelected'
                                          '${_stickerReplaceMode ? '-replace' : ''}',
                                        ),
                                        onConfirm: () {
                                          setState(() {
                                            _stickerBrowserOpen = false;
                                            _stickerReplaceMode = false;
                                          });
                                        },
                                        onStickerSelected: _onStickerPicked,
                                        initialCategory: _stickerSelected ==
                                                EditorStickerAction.emoji
                                            ? sticker_model.StickerCategory.emoji
                                            : _stickerSelected ==
                                                    EditorStickerAction.gif
                                                ? sticker_model
                                                    .StickerCategory.gif
                                                : sticker_model
                                                    .StickerCategory.trending,
                                      ),
                                    EditorTimelineDock(
                                      projectId: project.id,
                                      clips: clips,
                                      audioTracks: project.audioTracks,
                                      textLayers: project.textLayers,
                                      stickerLayers: project.stickerLayers,
                                      isAdding: isImporting,
                                      onAddMedia: _importVideos,
                                      onSelectOriginalAudio:
                                          _onSelectOriginalAudio,
                                      onVideoClipTap: _onVideoClipTap,
                                      showAudioLanes: true,
                                      textTrimMode: false,
                                      stickerTrimMode: _stickerTimelineTrimMode,
                                    ),
                                  ],
                                )
                          : pipMode
                              ? Column(
                                  key: const ValueKey('pip-dock'),
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    EditorPipPanel(
                                      isAdding: isImporting,
                                      selectedLayer: () {
                                        final id = ref.watch(
                                          selectedPipLayerIdProvider(
                                            project.id,
                                          ),
                                        );
                                        if (id == null) return null;
                                        for (final layer
                                            in project.pipLayers) {
                                          if (layer.id == id) return layer;
                                        }
                                        return null;
                                      }(),
                                      onConfirm: _clearToolDrafts,
                                      onAddPipVideo: () async {
                                        final playback =
                                            ref.read(editorPlaybackProvider);
                                        final timelineMs = playback.isReady
                                            ? playback.position.inMilliseconds
                                            : 0;
                                        await ref
                                            .read(
                                              editorActionProvider.notifier,
                                            )
                                            .addPipLayer(
                                              projectId: widget.projectId,
                                              timelineStartMs: timelineMs,
                                              context: context,
                                            );
                                      },
                                      onAddPipImage: () async {
                                        final playback =
                                            ref.read(editorPlaybackProvider);
                                        final timelineMs = playback.isReady
                                            ? playback.position.inMilliseconds
                                            : 0;
                                        await ref
                                            .read(
                                              editorActionProvider.notifier,
                                            )
                                            .addPipImageLayer(
                                              projectId: widget.projectId,
                                              timelineStartMs: timelineMs,
                                              context: context,
                                            );
                                      },
                                      onChanged: (layer) {
                                        unawaited(
                                          ref
                                              .read(
                                                editorActionProvider.notifier,
                                              )
                                              .updatePipLayer(
                                                projectId: widget.projectId,
                                                layer: layer,
                                              ),
                                        );
                                      },
                                      onBringToFront: () => unawaited(
                                        _reorderSelectedPip(
                                          OverlayOrderOp.bringToFront,
                                        ),
                                      ),
                                      onBringForward: () => unawaited(
                                        _reorderSelectedPip(
                                          OverlayOrderOp.bringForward,
                                        ),
                                      ),
                                      onSendBackward: () => unawaited(
                                        _reorderSelectedPip(
                                          OverlayOrderOp.sendBackward,
                                        ),
                                      ),
                                      onSendToBack: () => unawaited(
                                        _reorderSelectedPip(
                                          OverlayOrderOp.sendToBack,
                                        ),
                                      ),
                                      onDelete: () async {
                                        final id = ref.read(
                                          selectedPipLayerIdProvider(
                                            project.id,
                                          ),
                                        );
                                        if (id == null) return;
                                        final ok = await ref
                                            .read(
                                              editorActionProvider.notifier,
                                            )
                                            .deletePipLayer(
                                              projectId: widget.projectId,
                                              layerId: id,
                                            );
                                        if (!mounted) return;
                                        if (ok) {
                                          ref
                                              .read(
                                                selectedPipLayerIdProvider(
                                                  project.id,
                                                ).notifier,
                                              )
                                              .state = null;
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content: Text('PIP deleted'),
                                            ),
                                          );
                                        } else {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Could not delete PIP',
                                              ),
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                    EditorTimelineDock(
                                      projectId: project.id,
                                      clips: clips,
                                      audioTracks: project.audioTracks,
                                      textLayers: project.textLayers,
                                      stickerLayers: project.stickerLayers,
                                      isAdding: isImporting,
                                      onAddMedia: _importVideos,
                                      onSelectOriginalAudio:
                                          _onSelectOriginalAudio,
                                      onVideoClipTap: _onVideoClipTap,
                                      showAudioLanes: true,
                                      textTrimMode: false,
                                    ),
                                  ],
                                )
                          : textMode
                              ? Column(
                                  key: const ValueKey('text-dock'),
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (_textStyleOpen)
                                      _textStyleDock(project: project)
                                    else if (_textTransformOpen)
                                      _textTransformDock(project: project)
                                    else if (_textAnimationOpen)
                                      _textAnimationDock(project: project)
                                    else
                                      EditorTextPanel(
                                        onConfirm: _clearToolDrafts,
                                        onAction: (action) =>
                                            _onTextAction(action, project),
                                        selected: _textSelected,
                                        timelineTrimMode: _textTimelineTrimMode,
                                        selectedTextLayerId: ref.watch(
                                          selectedTextLayerIdProvider(
                                            project.id,
                                          ),
                                        ),
                                        onEditText: ref.watch(
                                                      selectedTextLayerIdProvider(
                                                        project.id,
                                                      ),
                                                    ) !=
                                                    null
                                                ? _editSelectedTextLayer
                                                : null,
                                        onDeleteText: ref.watch(
                                                      selectedTextLayerIdProvider(
                                                        project.id,
                                                      ),
                                                    ) !=
                                                    null
                                                ? _deleteSelectedTextLayer
                                                : null,
                                        onDuplicateText: ref.watch(
                                                      selectedTextLayerIdProvider(
                                                        project.id,
                                                      ),
                                                    ) !=
                                                    null
                                                ? _duplicateSelectedTextLayer
                                                : null,
                                      ),
                                    EditorTimelineDock(
                                      projectId: project.id,
                                      clips: clips,
                                      audioTracks: project.audioTracks,
                                      textLayers: project.textLayers,
                                      stickerLayers: project.stickerLayers,
                                      isAdding: isImporting,
                                      onAddMedia: _importVideos,
                                      onSelectOriginalAudio: _onSelectOriginalAudio,
                                      onVideoClipTap: _onVideoClipTap,
                                      showAudioLanes: true,
                                      textTrimMode: _textTimelineTrimMode,
                                    ),
                                  ],
                                )
                          : filterMode
                              ? EditorFilterPanel(
                                  key: ValueKey(
                                    'filter-panel-${clips.isEmpty ? 'none' : clips[safeIndex].id}',
                                  ),
                                  state: ref.watch(draftClipFilterProvider) ??
                                      (clips.isEmpty
                                          ? const ClipFilterState()
                                          : clips[safeIndex].filter),
                                  onChanged: (next) {
                                    ref
                                        .read(
                                          draftClipFilterProvider.notifier,
                                        )
                                        .state = next;
                                    if (clips.isEmpty) return;
                                    _scheduleClipFilterSave(
                                      clipId: clips[safeIndex].id,
                                      filter: next,
                                    );
                                  },
                                  onConfirm: () {
                                    _filterDebounce?.cancel();
                                    final draft =
                                        ref.read(draftClipFilterProvider);
                                    if (clips.isNotEmpty && draft != null) {
                                      unawaited(
                                        ref
                                            .read(
                                              editorActionProvider.notifier,
                                            )
                                            .updateClipFilterState(
                                              projectId: widget.projectId,
                                              clipId: clips[safeIndex].id,
                                              filter: draft,
                                            ),
                                      );
                                    }
                                    _clearToolDrafts();
                                  },
                                )
                          : effectMode
                              ? EditorEffectsPanel(
                                  key: const ValueKey('effect-panel'),
                                  committedId: project.look.visualEffect,
                                  onPreview: (id) {
                                    ref
                                        .read(
                                          pendingVisualEffectProvider.notifier,
                                        )
                                        .state = id;
                                  },
                                  onCancel: _clearToolDrafts,
                                  onConfirm: (id) {
                                    unawaited(
                                      ref
                                          .read(editorActionProvider.notifier)
                                          .updatePreviewLook(
                                            projectId: widget.projectId,
                                            look: project.look.copyWith(
                                              visualEffect:
                                                  id == 'none' ? null : id,
                                              clearEffect: id == 'none',
                                            ),
                                          ),
                                    );
                                    _clearToolDrafts();
                                  },
                                )
                          : transitionMode && clips.length >= 2
                              ? Builder(
                                  key: const ValueKey('transition-panel'),
                                  builder: (context) {
                                    var outgoingIndex = safeIndex;
                                    if (outgoingIndex >= clips.length - 1) {
                                      outgoingIndex = clips.length - 2;
                                    }
                                    final outgoing = clips[outgoingIndex];
                                    final incoming = clips[outgoingIndex + 1];
                                    final maxMs = clampTransitionDurationMs(
                                      requestedMs: 2000,
                                      outgoingVisibleMs:
                                          outgoing.visibleDurationMs,
                                      incomingVisibleMs:
                                          incoming.visibleDurationMs,
                                    );
                                    return EditorTransitionPanel(
                                      initialType: outgoing.transitionType,
                                      initialDurationMs:
                                          outgoing.transitionDurationMs,
                                      maxDurationMs: maxMs < 80 ? 80 : maxMs,
                                      pairLabel:
                                          'Clip ${outgoingIndex + 1} → ${outgoingIndex + 2}',
                                      onCancel: _clearToolDrafts,
                                      onChanged: (type, durationMs) {
                                        unawaited(
                                          ref
                                              .read(
                                                editorActionProvider.notifier,
                                              )
                                              .applyClipTransition(
                                                projectId: widget.projectId,
                                                clipId: outgoing.id,
                                                transitionType: type,
                                                transitionDurationMs:
                                                    durationMs,
                                              ),
                                        );
                                      },
                                      onConfirm: (type, durationMs) async {
                                        final ok = await ref
                                            .read(
                                              editorActionProvider.notifier,
                                            )
                                            .applyClipTransition(
                                              projectId: widget.projectId,
                                              clipId: outgoing.id,
                                              transitionType: type,
                                              transitionDurationMs: durationMs,
                                            );
                                        if (!context.mounted) return;
                                        var label = 'No transition';
                                        if (type != null) {
                                          for (final item
                                              in clipTransitionCatalog) {
                                            if (item.id == type) {
                                              label = item.label;
                                              break;
                                            }
                                          }
                                        }
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              ok
                                                  ? '$label saved between clips'
                                                  : 'Could not save transition',
                                            ),
                                          ),
                                        );
                                        _clearToolDrafts();
                                      },
                                    );
                                  },
                                )
                          : speedMode && clips.isNotEmpty
                              ? EditorVideoSpeedPanel(
                                  key: const ValueKey('video-speed-panel'),
                                  clip: clips[safeIndex],
                                  onConfirm: _clearToolDrafts,
                                  onBack: _clearToolDrafts,
                                  onChanged: ({
                                    speed,
                                    speedCurve,
                                    speedCurveMid,
                                  }) {
                                    unawaited(
                                      ref
                                          .read(editorActionProvider.notifier)
                                          .updateVideoClipSpeed(
                                            projectId: widget.projectId,
                                            clipId: clips[safeIndex].id,
                                            speed: speed,
                                            speedCurve: speedCurve,
                                            speedCurveMid: speedCurveMid,
                                          ),
                                    );
                                  },
                                )
                          : cropMode && _cropDraft != null
                              ? EditorCropPanel(
                                  key: const ValueKey('crop-panel'),
                                  draft: _cropDraft!,
                                  onChanged: (next) =>
                                      setState(() => _cropDraft = next),
                                  onConfirm: () => _confirmCrop(project),
                                )
                              : Column(
                                  key: const ValueKey('editor-dock'),
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    EditorPlaybackBar(
                                      onSplit: clips.isEmpty
                                          ? null
                                          : () => unawaited(
                                                _splitAtPlayhead(project),
                                              ),
                                    ),
                                    EditorToolBar(
                                      speedEnabled: selectedAudio != null ||
                                          clips.isNotEmpty,
                                      onToolTap: (tool, available) =>
                                          _onToolTap(
                                        tool,
                                        available,
                                        project,
                                      ),
                                    ),
                                    const Divider(height: 1),
                                    EditorTimelineDock(
                                      projectId: project.id,
                                      clips: clips,
                                      audioTracks: project.audioTracks,
                                      textLayers: project.textLayers,
                                      stickerLayers: project.stickerLayers,
                                      isAdding: isImporting,
                                      onAddMedia: _importVideos,
                                      onSelectOriginalAudio: _onSelectOriginalAudio,
                                      onVideoClipTap: _onVideoClipTap,
                                      showAudioLanes: true,
                                      textTrimMode: _textTimelineTrimMode,
                                    ),
                                  ],
                                ),
                ),
                ),
                ),
              ],
            );
              },
            ),
          ),
          );
        },
      ),
        ],
      ),
    );
  }
}

class _EmptyPreview extends StatelessWidget {
  const _EmptyPreview({required this.onImport});

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.defaultPadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.video_library_outlined,
              size: 48,
              color: home.actionLabelColor.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 12),
            Text(
              'Add media to start editing',
              style: TextStyle(
                color: home.brandTextColor,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: 180,
              child: CustomButton(
                label: 'Import videos',
                onPressed: onImport,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
