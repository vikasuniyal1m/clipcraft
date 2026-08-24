// Editor screen — InShot-style chrome: preview, tools, timeline, export.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/api/api_result.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/widgets/custom_button.dart';
import '../../../core/widgets/error_state_widget.dart';
import '../../../core/widgets/loading_indicator.dart';
import '../../export/widgets/export_sheet.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/providers/projects_provider.dart';
import '../../projects/widgets/editor_home_background.dart';
import '../providers/editor_action_provider.dart';
import '../providers/editor_playback_provider.dart';
import '../providers/editor_provider.dart';
import '../widgets/editor_audio_panel.dart';
import '../widgets/editor_canvas_frame.dart';
import '../widgets/editor_canvas_panel.dart';
import '../widgets/editor_crop_panel.dart';
import '../widgets/editor_music_playback_binder.dart';
import '../widgets/editor_playback_bar.dart';
import '../widgets/editor_timeline_dock.dart';
import '../widgets/editor_tool_bar.dart';
import '../widgets/editor_tool_panel_shell.dart';
import '../widgets/editor_video_preview.dart';
import '../widgets/editor_volume_panel.dart';
import 'editor_music_browser_screen.dart';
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
  EditorAudioAction _audioSelected = EditorAudioAction.music;
  double _pinchBaseScale = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(analyticsServiceProvider).logScreenView('editor');
    });
  }

  Future<void> _importVideos() async {
    await ref.read(editorActionProvider.notifier).importVideos(
          projectId: widget.projectId,
          context: context,
        );
  }

  void _clearToolDrafts() {
    setState(() {
      _canvasDraft = null;
      _cropDraft = null;
      _audioOpen = false;
      _volumeOpen = false;
      _audioSelected = EditorAudioAction.music;
    });
    ref.read(selectedEditorToolProvider.notifier).state = null;
  }

  void _openCanvas(EditorProject project) {
    setState(() {
      _cropDraft = null;
      _audioOpen = false;
      _volumeOpen = false;
      _canvasDraft = project.canvas;
    });
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.canvas;
  }

  void _openAudio() {
    setState(() {
      _canvasDraft = null;
      _cropDraft = null;
      _audioOpen = true;
      _volumeOpen = false;
      _audioSelected = EditorAudioAction.music;
    });
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.audio;
  }

  Future<void> _openMusicBrowser() async {
    final result = await Navigator.of(context, rootNavigator: true).push<
        MusicBrowserResult>(
      MaterialPageRoute(
        builder: (_) => EditorMusicBrowserScreen(
          projectId: widget.projectId,
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      _audioOpen = true;
      _volumeOpen = false;
      _audioSelected = EditorAudioAction.music;
    });
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.audio;
    if (result?.added == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Music added to timeline')),
      );
    }
  }

  // Crop open path kept for next pass (Canvas first).
  // ignore: unused_element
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

    if (tool == EditorTool.edit) {
      if (_cropDraft != null) {
        _clearToolDrafts();
      } else {
        ref.read(selectedEditorToolProvider.notifier).state = null;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Crop next — pehle Canvas finalize karo'),
          ),
        );
      }
      return;
    }

    if (_canvasDraft != null || _cropDraft != null || _audioOpen) {
      _clearToolDrafts();
    }

    if (!available) {
      ref.read(selectedEditorToolProvider.notifier).state = null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${_toolLabel(tool)} coming soon')),
      );
    }
  }

  void _onAudioAction(EditorAudioAction action) {
    setState(() => _audioSelected = action);
    switch (action) {
      case EditorAudioAction.music:
        _openMusicBrowser();
        return;
      case EditorAudioAction.volume:
        setState(() => _volumeOpen = true);
        return;
      case EditorAudioAction.edit:
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Music edit / trim — next')),
        );
        return;
      case EditorAudioAction.effects:
      case EditorAudioAction.record:
      case EditorAudioAction.aiSpeech:
        final label = switch (action) {
          EditorAudioAction.effects => 'Effects',
          EditorAudioAction.record => 'Record',
          EditorAudioAction.aiSpeech => 'AI Speech',
          _ => 'Audio',
        };
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$label — next')),
        );
    }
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
    final toolMode = canvasMode || cropMode || audioMode;
    final gestureMode = canvasMode || cropMode;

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

          return EditorMusicPlaybackBinder(
            project: project,
            child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!toolMode)
                  _EditorTopBar(
                    canExport: clips.isNotEmpty,
                    onBack: () => context.pop(),
                    onHelp: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Tools: Canvas · Audio (Music/Effects/Record/AI) · Crop baad mein',
                          ),
                        ),
                      );
                    },
                    onExport: () => showEditorExportSheet(
                      context: context,
                      ref: ref,
                      project: project,
                    ),
                  )
                else
                  const SizedBox(height: 4),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        GestureDetector(
                          onScaleStart: gestureMode
                              ? (_) =>
                                  _onPreviewScaleStart(canvas: canvasMode)
                              : null,
                          onScaleUpdate: gestureMode
                              ? (d) => _onPreviewScaleUpdate(
                                    d,
                                    canvas: canvasMode,
                                  )
                              : null,
                          child: EditorCanvasFrame(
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
                                    cropOverride: _cropDraft,
                                    ignoreClipCrop: canvasMode,
                                  ),
                          ),
                        ),
                        if (toolMode && clips.isNotEmpty)
                          const EditorPreviewPlayButton(),
                      ],
                    ),
                  ),
                ),
                AnimatedSwitcher(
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
                  child: canvasMode && _canvasDraft != null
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
                                    clipMuted: ref.watch(
                                      clipMutedProvider(project.id),
                                    ),
                                    clipVolumePercent: 100,
                                    musicTrack: project.audioTracks.isEmpty
                                        ? null
                                        : project.audioTracks.first,
                                    onConfirm: _clearToolDrafts,
                                    onBack: () =>
                                        setState(() => _volumeOpen = false),
                                    onToggleMute: () {
                                      final muted = ref.read(
                                        clipMutedProvider(project.id),
                                      );
                                      ref
                                          .read(
                                            clipMutedProvider(project.id)
                                                .notifier,
                                          )
                                          .state = !muted;
                                    },
                                    onMusicVolume: (v) {
                                      final track =
                                          project.audioTracks.firstOrNull;
                                      if (track == null) return;
                                      ref
                                          .read(editorActionProvider.notifier)
                                          .updateAudioTrack(
                                            projectId: widget.projectId,
                                            trackId: track.id,
                                            volume: v,
                                          );
                                    },
                                    onDenoise: (enabled) {
                                      final track =
                                          project.audioTracks.firstOrNull;
                                      if (track == null) return;
                                      ref
                                          .read(editorActionProvider.notifier)
                                          .updateAudioTrack(
                                            projectId: widget.projectId,
                                            trackId: track.id,
                                            denoise: enabled,
                                          );
                                    },
                                  )
                                else
                                  EditorAudioPanel(
                                    onConfirm: _clearToolDrafts,
                                    onAction: _onAudioAction,
                                    hasMusic: project.audioTracks.isNotEmpty,
                                    selected: _audioSelected,
                                  ),
                                EditorTimelineDock(
                                  projectId: project.id,
                                  clips: clips,
                                  audioTracks: project.audioTracks,
                                  isAdding: isImporting,
                                  onAddMedia: _importVideos,
                                  showAudioLanes: true,
                                ),
                              ],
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
                                    const EditorPlaybackBar(),
                                    EditorToolBar(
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
                                      isAdding: isImporting,
                                      onAddMedia: _importVideos,
                                    ),
                                  ],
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
    );
  }
}
class _EditorTopBar extends StatelessWidget {
  const _EditorTopBar({
    required this.canExport,
    required this.onBack,
    required this.onHelp,
    required this.onExport,
  });

  final bool canExport;
  final VoidCallback onBack;
  final VoidCallback onHelp;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 8, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: onBack,
            icon: Icon(Icons.arrow_back_rounded, color: home.brandTextColor),
          ),
          IconButton(
            tooltip: 'Help',
            onPressed: onHelp,
            icon: Icon(
              Icons.help_outline_rounded,
              color: home.actionLabelColor,
            ),
          ),
          const Spacer(),
          TextButton(
            onPressed: canExport ? onExport : null,
            child: Text(
              'Export',
              style: TextStyle(
                color: canExport
                    ? home.linkTextColor
                    : home.actionLabelColor.withValues(alpha: 0.4),
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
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
