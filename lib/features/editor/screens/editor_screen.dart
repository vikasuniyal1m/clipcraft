// Editor screen — InShot-style chrome: preview, tools, timeline, export.

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ai/ai_env.dart';
import '../../../core/ai/caption_share_pack.dart';
import '../../../core/api/api_result.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/adaptive_layout.dart';
import '../../../core/widgets/custom_dialog.dart';
import '../../../core/widgets/error_state_widget.dart';
import '../../../core/widgets/loading_indicator.dart';
import '../../export/widgets/export_sheet.dart';
import '../../projects/models/audio_track.dart';
import '../../projects/models/chroma_key_state.dart';
import '../../projects/models/clip_filter_state.dart';
import '../../projects/models/clip_transition.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/models/overlay_stack.dart';
import '../../projects/models/pip_layer.dart';
import '../../projects/models/sticker.dart' as sticker_model;
import '../../projects/models/sticker_layer.dart';
import '../../projects/models/text_layer.dart';
import '../providers/beat_provider.dart';
import '../providers/ai_credits_provider.dart';
import '../providers/editor_action_provider.dart';
import '../providers/editor_history_provider.dart';
import '../utils/auto_color_grade.dart';
import '../utils/beat_detect.dart';
import '../utils/editor_ui_scale.dart';

import '../providers/editor_playback_provider.dart';
import '../providers/editor_provider.dart';
import '../providers/recent_text_styles_provider.dart';
import '../providers/waveform_provider.dart';
import '../utils/timeline_layout.dart';
import '../widgets/editor_audio_clip_beat_panel.dart';
import '../widgets/editor_audio_clip_fade_panel.dart';
import '../widgets/editor_audio_clip_panel.dart';
import '../widgets/editor_audio_clip_speed_panel.dart';
import '../widgets/editor_video_clip_panel.dart';
import '../widgets/editor_magic_erase_panel.dart';
import '../widgets/editor_chroma_panel.dart';
import '../ml/video_magic_erase_processor.dart';
import '../widgets/editor_video_clip_keyframe_panel.dart';
import '../widgets/editor_video_clip_rotate_panel.dart';
import '../widgets/editor_video_clip_stabilize_panel.dart';
import '../widgets/editor_video_clip_opacity_panel.dart';
import '../widgets/editor_video_clip_mask_panel.dart';
import '../widgets/editor_precut_panel.dart';
import '../widgets/editor_voice_effect_panel.dart';
import '../widgets/editor_background_panel.dart';
import '../widgets/editor_video_speed_panel.dart';
import '../utils/stabilize_clip_bake.dart';
import '../widgets/editor_audio_clip_tone_panel.dart';
import '../widgets/editor_audio_clip_trim_panel.dart';
import '../widgets/editor_audio_clip_volume_panel.dart';
import '../widgets/editor_sticker_controls.dart';
import '../widgets/editor_sticker_panel.dart';
import '../widgets/editor_sticker_transform_panel.dart';
import '../widgets/editor_filter_panel.dart';
import '../widgets/editor_text_animation_panel.dart';
import '../models/caption_cue.dart';
import '../models/viral_edit_template.dart';
import '../widgets/editor_intro_outro_panel.dart';
import '../widgets/editor_ai_panel.dart';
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
import '../widgets/editor_studio_chrome.dart';
import '../widgets/editor_text_input_dialog.dart';
import '../../projects/providers/pending_sticker_provider.dart';
import '../../projects/providers/projects_provider.dart';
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

class _EditorScreenState extends ConsumerState<EditorScreen>
    with WidgetsBindingObserver {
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

  /// Live slider value while the Beat sensitivity thumb is held.
  ///
  /// Null between drags, so the committed provider value shows through.
  double? _beatSensitivity;
  bool _beatSyncing = false;
  bool _textOpen = false;
  EditorTextAction _textSelected = EditorTextAction.addText;
  bool _textStyleOpen = false;
  bool _textTransformOpen = false;
  bool _poseTrackBusy = false;
  bool _textTimelineTrimMode = false;
  bool _textAnimationOpen = false;
  bool _introOutroOpen = false;
  bool _stickerOpen = false;
  EditorStickerAction _stickerSelected = EditorStickerAction.addSticker;
  bool _stickerTransformOpen = false;
  bool _stickerAnimationOpen = false;
  bool _stickerTimelineTrimMode = false;
  bool _stickerReplaceMode = false;
  bool _stickerBrowserOpen = false;
  bool _filterOpen = false;
  bool _effectOpen = false;
  bool _transitionOpen = false;
  bool _videoSpeedOpen = false;
  bool _videoOpacityOpen = false;
  bool _videoMaskOpen = false;
  bool _videoPrecutOpen = false;
  bool _voiceEffectOpen = false;
  bool _voiceEffectApplyAll = false;
  bool _backgroundOpen = false;
  bool _pipOpen = false;
  bool _videoClipActionsOpen = false;
  bool _aiOpen = false;
  EditorAiAction? _aiBusy;
  String? _aiLanguage;
  CaptionStyle _captionStyle = CaptionStyle.classic;
  double _aiProgress = 0;
  String? _aiStatus;
  String? _aiError;
  int _aiSilenceDepth = 1;
  EditorVideoClipAction? _videoClipSubpanel;
  double _keyframeOpacityDraft = 1;

  /// Live chroma values while a Cutout slider is held.
  ///
  /// Null between drags, so the persisted clip / PIP value shows through.
  ChromaKeyState? _chromaDraft;
  bool _reverseBusy = false;
  bool _freezeBusy = false;
  bool _reframeBusy = false;
  bool _privacyBlurBusy = false;
  bool _personCutoutBusy = false;
  bool _magicEraseBusy = false;
  bool _magicEraseBrushOpen = false;
  String? _magicEraseFramePath;
  String? _magicEraseClipId;
  bool _stabilizeBusy = false;
  bool _autoColorGradeBusy = false;
  bool _immersivePreview = false;
  double _pinchBaseScale = 0;
  Timer? _mixDebounce;
  Timer? _filterDebounce;
  Timer? _textDebounce;
  Timer? _stickerDebounce;
  // Pending debounced saves, flushed on dispose so a quick exit after a
  // slider/drag doesn't silently drop the last edit.
  VoidCallback? _flushMix;
  VoidCallback? _flushFilter;
  VoidCallback? _flushSticker;
  VoidCallback? _flushText;
  late final ProviderContainer _container;
  int _recordOriginTimelineMs = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _container = ProviderScope.containerOf(context, listen: false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(analyticsServiceProvider).logScreenView('editor');
      unawaited(_applyPendingWhatsNewSticker());
    });
  }

  /// Places a sticker chosen from home What's New once the project is ready.
  Future<void> _applyPendingWhatsNewSticker() async {
    final stickerId = ref.read(pendingStickerIdProvider);
    if (stickerId == null) return;
    try {
      await ref.read(editorProjectProvider(widget.projectId).future);
    } catch (_) {
      return;
    }
    if (!mounted) return;
    ref.read(pendingStickerIdProvider.notifier).state = null;
    await _onStickerPicked(stickerId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sticker added — drag to place')),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Flush any debounced sticker/text/filter/mix edits before the OS suspends
    // or terminates the app so work is never lost on restart.
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      _flushPendingEdits();
    }
  }

  void _flushPendingEdits() {
    if (_mixDebounce?.isActive ?? false) {
      _mixDebounce?.cancel();
      _flushMix?.call();
    }
    if (_filterDebounce?.isActive ?? false) {
      _filterDebounce?.cancel();
      _flushFilter?.call();
    }
    if (_stickerDebounce?.isActive ?? false) {
      _stickerDebounce?.cancel();
      _flushSticker?.call();
    }
    if (_textDebounce?.isActive ?? false) {
      _textDebounce?.cancel();
      _flushText?.call();
    }

    // Persist any active, unconfirmed tool drafts so backgrounding or OS
    // termination never silently discards in-progress adjustments.
    final project =
        _container.read(editorProjectProvider(widget.projectId)).asData?.value;
    if (project == null) return;
    final actions = _container.read(editorActionProvider.notifier);

    final canvasDraft = _canvasDraft;
    if (canvasDraft != null) {
      final saved = project.canvas;
      if (canvasDraft.preset != saved.preset ||
          canvasDraft.contentScale != saved.contentScale ||
          canvasDraft.contentOffsetX != saved.contentOffsetX ||
          canvasDraft.contentOffsetY != saved.contentOffsetY) {
        unawaited(
          actions.updateCanvas(
            projectId: widget.projectId,
            canvas: canvasDraft,
          ),
        );
      }
    }

    final clips = project.videoClips;
    if (clips.isEmpty) return;
    final selectedIndex = _container
        .read(selectedClipIndexProvider(project.id))
        .clamp(0, clips.length - 1);
    final selectedClip = clips[selectedIndex];

    final cropDraft = _cropDraft;
    if (cropDraft != null &&
        (cropDraft.zoom != selectedClip.cropZoom ||
            cropDraft.offsetX != selectedClip.cropOffsetX ||
            cropDraft.offsetY != selectedClip.cropOffsetY ||
            cropDraft.aspect.name != selectedClip.cropAspectKey ||
            cropDraft.rotationDegrees != 0)) {
      final extraRotation = cropDraft.rotationDegrees;
      // Zero the relative rotation delta so resuming and tapping Confirm won't
      // apply the same rotation twice.
      if (extraRotation != 0) {
        _cropDraft = cropDraft.copyWith(rotationDegrees: 0);
      }
      unawaited(
        actions.updateClipCrop(
          projectId: widget.projectId,
          clipId: selectedClip.id,
          cropZoom: cropDraft.zoom,
          cropOffsetX: cropDraft.offsetX,
          cropOffsetY: cropDraft.offsetY,
          cropAspectKey: cropDraft.aspect.name,
          extraRotationDegrees: extraRotation,
        ),
      );
    }

    final chromaDraft = _chromaDraft;
    if (chromaDraft != null && chromaDraft != selectedClip.chromaKey) {
      unawaited(
        actions.updateClipChromaKey(
          projectId: widget.projectId,
          clipId: selectedClip.id,
          chromaKey: chromaDraft,
        ),
      );
    }

    final filterDraft = _container.read(draftClipFilterProvider);
    if (filterDraft != null && filterDraft != selectedClip.filter) {
      unawaited(
        actions.updateClipFilterState(
          projectId: widget.projectId,
          clipId: selectedClip.id,
          filter: filterDraft,
        ),
      );
    }
  }

  Future<void> _saveDraftNow({bool showFeedback = true}) async {
    _flushPendingEdits();
    await ref.read(editorActionProvider.notifier).waitForPendingSaves();
    final project =
        ref.read(editorProjectProvider(widget.projectId)).asData?.value;
    if (project != null) {
      await ref.read(projectRepositoryProvider).saveProject(project);
    }
    ref.invalidate(projectsListProvider);
    if (!mounted || !showFeedback) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Draft saved'),
          duration: Duration(seconds: 1),
        ),
      );
  }

  Future<void> _handleBack() async {
    _flushPendingEdits();
    await ref.read(editorActionProvider.notifier).waitForPendingSaves();
    ref.invalidate(projectsListProvider);
    if (!mounted) return;
    context.pop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _flushPendingEdits();
    _mixDebounce?.cancel();
    _filterDebounce?.cancel();
    _textDebounce?.cancel();
    _stickerDebounce?.cancel();
    // These providers are global (not per-project): clear them so the next
    // project doesn't open with this one's in-flight draft.
    final container = _container;
    Future.microtask(() {
      container.read(draftPreviewLookProvider.notifier).state = null;
      container.read(draftClipFilterProvider.notifier).state = null;
      container.read(draftClipTintProvider.notifier).state = null;
      container.read(liveTextLayerProvider.notifier).state = null;
      container.read(liveStickerTimelineLayerProvider.notifier).state = null;
      container.read(liveMixDraftProvider.notifier).state = null;
    });
    super.dispose();
  }

  Future<void> _importVideos() async {
    await ref.read(editorActionProvider.notifier).importVideos(
          projectId: widget.projectId,
          context: context,
        );
  }

  Future<void> _undoEdit() async {
    final ok =
        await ref.read(editorActionProvider.notifier).undo(widget.projectId);
    if (ok && mounted) {
      _clearToolDrafts();
      ref.read(selectedEditorToolProvider.notifier).state = null;
    }
  }

  Future<void> _redoEdit() async {
    final ok =
        await ref.read(editorActionProvider.notifier).redo(widget.projectId);
    if (ok && mounted) {
      _clearToolDrafts();
      ref.read(selectedEditorToolProvider.notifier).state = null;
    }
  }

  void _toggleImmersivePreview() {
    setState(() {
      _immersivePreview = !_immersivePreview;
      if (_immersivePreview) {
        _clearToolDrafts();
        ref.read(selectedEditorToolProvider.notifier).state = null;
      }
    });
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
      _introOutroOpen = false;
      _textTimelineTrimMode = false;
      _stickerOpen = false;
      _stickerSelected = EditorStickerAction.addSticker;
      _stickerTransformOpen = false;
      _stickerAnimationOpen = false;
      _stickerTimelineTrimMode = false;
      _stickerReplaceMode = false;
      _stickerBrowserOpen = false;
      _filterOpen = false;
      _effectOpen = false;
      _transitionOpen = false;
      _videoSpeedOpen = false;
      _videoOpacityOpen = false;
      _videoMaskOpen = false;
      _videoPrecutOpen = false;
      _voiceEffectOpen = false;
      _backgroundOpen = false;
      _pipOpen = false;
      _videoClipActionsOpen = false;
      _videoClipSubpanel = null;
      // A running AI job keeps its panel state so progress is not lost.
      if (_aiBusy == null) {
        _aiOpen = false;
        _aiProgress = 0;
        _aiStatus = null;
        _aiError = null;
      }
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

  void _openAi() {
    setState(() {
      _canvasDraft = null;
      _cropDraft = null;
      _audioOpen = false;
      _textOpen = false;
      _stickerOpen = false;
      _pipOpen = false;
      _filterOpen = false;
      _effectOpen = false;
      _transitionOpen = false;
      _aiOpen = true;
      _aiStatus = null;
      _aiError = null;
      _aiProgress = 0;
    });
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.ai;
  }

  /// Picks a caption look, restyling captions already on the timeline.
  Future<void> _onCaptionStyleChanged(CaptionStyle style) async {
    if (style == _captionStyle) return;
    setState(() => _captionStyle = style);
    await ref.read(editorActionProvider.notifier).restyleCaptions(
          projectId: widget.projectId,
          style: style,
        );
  }

  Future<void> _onClearCaptions() async {
    final removed =
        await ref.read(editorActionProvider.notifier).clearCaptions(
              widget.projectId,
            );
    if (!mounted) return;
    setState(() {
      _aiError = null;
      _aiStatus = removed > 0 ? null : 'No captions to clear';
    });
    if (removed > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$removed captions removed')),
      );
    }
  }

  Future<void> _showSharePackDialog(CaptionSharePack pack) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Share copy'),
          content: SingleChildScrollView(
            child: SelectableText(pack.clipboardText),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
            FilledButton(
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(text: pack.clipboardText),
                );
                if (context.mounted) Navigator.of(context).pop();
                if (!mounted) return;
                ScaffoldMessenger.of(this.context).showSnackBar(
                  const SnackBar(content: Text('Copied share copy')),
                );
              },
              child: const Text('Copy'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(context).pop();
                final actions = ref.read(editorActionProvider.notifier);
                final projectAsync =
                    ref.read(editorProjectProvider(widget.projectId));
                final project = projectAsync.asData?.value;
                final playhead = project == null
                    ? 0
                    : _playheadTimelineMs(project);
                setState(() {
                  _aiBusy = EditorAiAction.aiVoice;
                  _aiProgress = 0;
                  _aiError = null;
                  _aiStatus = 'Generating AI voice…';
                });
                final result = await actions.addAiVoiceover(
                  projectId: widget.projectId,
                  timelineStartMs: playhead,
                  scriptOverride: pack.voiceScript,
                );
                if (!mounted) return;
                setState(() {
                  _aiBusy = null;
                  _aiError = result.errorMessage;
                  _aiStatus = result.errorMessage == null
                      ? 'AI Voice added to timeline'
                      : null;
                });
              },
              child: const Text('Speak'),
            ),
          ],
        );
      },
    );
  }

  int _aiJobToken = 0;

  void _cancelActiveAiJob() {
    if (_aiBusy == null) return;
    _aiJobToken++;
    setState(() {
      _aiBusy = null;
      _aiProgress = 0;
      _aiError = null;
      _aiStatus = 'AI task cancelled';
    });
  }

  /// Ask AI entry: prompt dialog first (no busy / "Listening…" on tap).
  Future<void> _runAskAiAssistant(EditorProject project) async {
    final message = await showDialog<String>(
      context: context,
      builder: (ctx) => const _AskAiPromptDialog(),
    );
    if (!mounted) return;
    if (message == null || message.trim().isEmpty) return;

    final jobToken = ++_aiJobToken;
    setState(() {
      _aiBusy = EditorAiAction.assistantChat;
      _aiProgress = 0;
      _aiError = null;
      _aiStatus = 'Finding the right tool…';
    });
    try {
      final result =
          await ref.read(llmRepositoryProvider).suggestEditorAction(message);
      if (!mounted || jobToken != _aiJobToken) return;
      switch (result) {
        case Failure(:final message):
          setState(() {
            _aiError = message;
            _aiStatus = null;
          });
          return;
        case Success(:final data):
          final mapped = switch (data.action) {
            'autoCaption' => EditorAiAction.autoCaption,
            'aiCut' => EditorAiAction.aiCut,
            'sceneCut' => EditorAiAction.sceneCut,
            'beatSync' => EditorAiAction.beatSync,
            'highlightReel' => EditorAiAction.highlightReel,
            'sharePack' => EditorAiAction.sharePack,
            'rewriteHooks' => EditorAiAction.rewriteHooks,
            'translateCaptions' => EditorAiAction.translateCaptions,
            'aiVoice' => EditorAiAction.aiVoice,
            _ => null,
          };
          if (mapped == null) {
            setState(() {
              _aiError = data.detail.isEmpty
                  ? 'Try: “add captions”, “remove silence”, “hashtags”.'
                  : data.detail;
              _aiStatus = null;
            });
            return;
          }
          final label = switch (mapped) {
            EditorAiAction.autoCaption => 'Auto Captions',
            EditorAiAction.aiCut => 'Remove Silence',
            EditorAiAction.sceneCut => 'Scene Cut',
            EditorAiAction.beatSync => 'Beat Sync',
            EditorAiAction.highlightReel => 'Highlight Reel',
            EditorAiAction.sharePack => 'Share Copy',
            EditorAiAction.rewriteHooks => 'Rewrite Hooks',
            EditorAiAction.translateCaptions => 'Translate',
            EditorAiAction.aiVoice => 'AI Voice',
            EditorAiAction.assistantChat => 'Ask AI',
            EditorAiAction.viralTemplate => 'Templates',
            EditorAiAction.shotSuggestions => 'Shot Ideas',
            EditorAiAction.scriptToTimeline => 'Script',
            EditorAiAction.regenerateVariant => 'Variants',
          };
          final detail = data.detail.trim();
          final confirmed = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text('Run $label?'),
              content: Text(
                detail.isEmpty
                    ? 'Ask AI matched “$message” to $label.'
                    : detail,
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Not now'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text('Run $label'),
                ),
              ],
            ),
          );
          if (!mounted) return;
          if (confirmed != true) {
            setState(() {
              _aiStatus = 'Cancelled — $label not run';
              _aiError = null;
            });
            return;
          }
          await _onAiAction(mapped, project, continueFromAskAi: true);
      }
    } finally {
      if (mounted && _aiBusy == EditorAiAction.assistantChat) {
        setState(() {
          _aiBusy = null;
          _aiProgress = 0;
        });
      }
    }
  }

  Future<void> _pickAndApplyViralTemplate(EditorProject project) async {
    final picked = await showModalBottomSheet<ViralEditTemplate>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              const ListTile(
                title: Text(
                  'AutoCut / Viral templates',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              for (final template in kViralEditTemplates)
                ListTile(
                  title: Text(template.label),
                  subtitle: Text(template.subtitle),
                  onTap: () => Navigator.pop(ctx, template),
                ),
            ],
          ),
        );
      },
    );
    if (!mounted || picked == null) return;
    final depth = _aiSilenceDepth.clamp(0, 2);
    setState(() {
      _aiBusy = EditorAiAction.viralTemplate;
      _aiStatus = 'Applying ${picked.label}…';
      _aiError = null;
    });
    final result =
        await ref.read(editorActionProvider.notifier).applyViralTemplate(
              projectId: widget.projectId,
              template: picked,
              noiseDb: switch (depth) {
                0 => -40,
                2 => -26,
                _ => -32,
              },
              minSilenceMs: switch (depth) {
                0 => 900,
                2 => 350,
                _ => 600,
              },
              silencePaddingMs: switch (depth) {
                0 => 200,
                2 => 40,
                _ => 120,
              },
            );
    if (!mounted) return;
    setState(() {
      _aiBusy = null;
      _aiStatus = result.summary;
      _aiError = result.errorMessage;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result.summary)),
    );
  }

  Future<bool> _consumeAiCreditOrToast() async {
    final allowed = await ref.read(aiCreditsProvider.notifier).consume();
    if (!mounted) return false;
    if (!allowed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Daily AI credits used up — unlock Pro or try tomorrow'),
        ),
      );
    }
    return allowed;
  }

  Future<void> _runScriptToTimeline() async {
    final controller = TextEditingController();
    final script = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Script → timeline'),
        content: TextField(
          controller: controller,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: 'Paste a script or topic beats…',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (!mounted || script == null || script.trim().isEmpty) return;
    setState(() {
      _aiBusy = EditorAiAction.scriptToTimeline;
      _aiStatus = 'Laying script on timeline…';
      _aiError = null;
    });
    final result =
        await ref.read(editorActionProvider.notifier).applyScriptToTimeline(
              projectId: widget.projectId,
              script: script,
            );
    if (!mounted) return;
    setState(() {
      _aiBusy = null;
      _aiStatus = result.errorMessage == null
          ? 'Added ${result.beatCount} beats'
          : null;
      _aiError = result.errorMessage;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.errorMessage ?? 'Script · ${result.beatCount} beats',
        ),
      ),
    );
  }

  Future<void> _showShotSuggestions(EditorProject project) async {
    final durationSec = (project.timelineDurationMs / 1000).round();
    final clipCount = project.videoClips.length;
    final hasCaptions = project.textLayers.any((l) => l.isCaption);
    final hasMusic = project.audioTracks.any((t) => t.lane == 0);
    final tips = <String>[
      if (clipCount >= 2)
        'Run Highlights to keep the strongest ~30s'
      else
        'Import 2+ clips so Highlights / Beat Sync have options',
      if (!hasCaptions) 'Add Auto Captions for Reels retention',
      if (!hasMusic) 'Drop a Hot / Cinematic track under Audio → Music',
      if (durationSec > 60) 'AI Cut (Deep) to tighten long talking takes',
      if (project.textLayers.isEmpty)
        'Text → Intro → Reels Hook for a cold open',
      'Export → Cover Capture a punchy mid-frame thumbnail',
      'Filter → Beauty for talking-head polish',
    ];
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              const ListTile(
                title: Text(
                  'Shot suggestions',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                subtitle: Text('Quick next moves for this timeline'),
              ),
              for (final tip in tips)
                ListTile(
                  leading: const Icon(Icons.lightbulb_outline_rounded),
                  title: Text(tip),
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _onAiAction(
    EditorAiAction action,
    EditorProject project, {
    bool continueFromAskAi = false,
  }) async {
    // Ask AI: show the prompt FIRST — never flash "Listening…" on tap.
    if (action == EditorAiAction.assistantChat && !continueFromAskAi) {
      if (_aiBusy != null) return;
      final allowed = await ref.read(aiCreditsProvider.notifier).consume();
      if (!mounted) return;
      if (!allowed) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Daily AI credits used up — unlock Pro or try tomorrow'),
          ),
        );
        return;
      }
      await _runAskAiAssistant(project);
      return;
    }

    if (action == EditorAiAction.viralTemplate) {
      if (_aiBusy != null) return;
      if (!await _consumeAiCreditOrToast()) return;
      await _pickAndApplyViralTemplate(project);
      return;
    }

    if (action == EditorAiAction.shotSuggestions) {
      if (_aiBusy != null) return;
      await _showShotSuggestions(project);
      return;
    }

    if (action == EditorAiAction.scriptToTimeline) {
      if (_aiBusy != null) return;
      if (!await _consumeAiCreditOrToast()) return;
      await _runScriptToTimeline();
      return;
    }

    if (action == EditorAiAction.regenerateVariant) {
      if (_aiBusy != null) return;
      if (!await _consumeAiCreditOrToast()) return;
      setState(() {
        _aiBusy = EditorAiAction.regenerateVariant;
        _aiStatus = 'Regenerating variant…';
        _aiError = null;
      });
      final result = await ref
          .read(editorActionProvider.notifier)
          .regenerateEditVariant(projectId: widget.projectId);
      if (!mounted) return;
      setState(() {
        _aiBusy = null;
        _aiStatus = result.summary;
        _aiError = result.errorMessage;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.summary)),
      );
      return;
    }

    // Ask AI chains into a real tool while still "busy" — allow that path only.
    if (_aiBusy != null && !continueFromAskAi) return;
    setState(() {
      _aiBusy = action;
      _aiProgress = 0;
      _aiError = null;
      _aiStatus = switch (action) {
        EditorAiAction.autoCaption => 'Listening to your video…',
        EditorAiAction.sceneCut => 'Looking for scene changes…',
        EditorAiAction.beatSync => 'Listening for beats…',
        EditorAiAction.highlightReel => 'Ranking your clips…',
        EditorAiAction.aiCut => 'Looking for silent gaps…',
        EditorAiAction.sharePack => 'Writing title & hashtags…',
        EditorAiAction.rewriteHooks => 'Rewriting captions…',
        EditorAiAction.translateCaptions => 'Translating captions…',
        EditorAiAction.aiVoice => 'Generating AI voice…',
        EditorAiAction.assistantChat => 'Ask AI…',
        EditorAiAction.viralTemplate => 'Applying template…',
        EditorAiAction.shotSuggestions => 'Suggesting shots…',
        EditorAiAction.scriptToTimeline => 'Laying script on timeline…',
        EditorAiAction.regenerateVariant => 'Regenerating variant…',
      };
    });

    final actions = ref.read(editorActionProvider.notifier);
    try {

      if (action == EditorAiAction.sharePack) {
        final result = await actions.generateSharePack(
          projectId: widget.projectId,
          languageCode: _aiLanguage,
        );
        if (!mounted) return;
        setState(() {
          _aiError = result.errorMessage;
          _aiStatus =
              result.errorMessage == null ? 'Share copy ready' : null;
        });
        if (result.pack != null) {
          await _showSharePackDialog(result.pack!);
        }
        return;
      }

      if (action == EditorAiAction.rewriteHooks) {
        final result = await actions.rewriteCaptionHooks(
          projectId: widget.projectId,
        );
        if (!mounted) return;
        setState(() {
          _aiError = result.errorMessage;
          _aiStatus = result.errorMessage == null
              ? 'Rewrote ${result.updatedCount} captions'
              : null;
        });
        if (result.errorMessage == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Rewrote ${result.updatedCount} captions'),
            ),
          );
        }
        return;
      }

      if (action == EditorAiAction.translateCaptions) {
        final code = _aiLanguage;
        if (code == null || code.isEmpty) {
          if (!mounted) return;
          setState(() => _aiError = 'Pick a language chip first (not Auto).');
          return;
        }
        final result = await actions.translateCaptions(
          projectId: widget.projectId,
          languageCode: code,
        );
        if (!mounted) return;
        setState(() {
          _aiError = result.errorMessage;
          _aiStatus = result.errorMessage == null
              ? 'Translated ${result.updatedCount} captions'
              : null;
        });
        if (result.errorMessage == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Translated ${result.updatedCount} captions'),
            ),
          );
        }
        return;
      }

      if (action == EditorAiAction.aiVoice) {
        final playhead = _playheadTimelineMs(project);
        final result = await actions.addAiVoiceover(
          projectId: widget.projectId,
          timelineStartMs: playhead,
        );
        if (!mounted) return;
        setState(() {
          _aiError = result.errorMessage;
          _aiStatus =
              result.errorMessage == null ? 'AI Voice added to timeline' : null;
        });
        if (result.errorMessage == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('AI Voice added')),
          );
        }
        return;
      }

      if (action == EditorAiAction.autoCaption) {
        final result = await actions.autoCaptionProject(
          projectId: widget.projectId,
          languageCode: _aiLanguage,
          style: _captionStyle,
          onProgress: (value) {
            if (!mounted) return;
            setState(() => _aiProgress = value);
          },
        );
        if (!mounted) return;
        setState(() {
          // A partial run still adds captions, so show the warning as the
          // error line while keeping the success count in the status line.
          _aiError = result.errorMessage ?? result.warningMessage;
          _aiStatus = result.errorMessage == null
              ? '${result.captionCount} captions added'
              : null;
        });
        if (result.errorMessage == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${result.captionCount} captions added'),
            ),
          );
        }
        return;
      }

      if (action == EditorAiAction.highlightReel) {
        final result = await actions.buildHighlightReel(
          projectId: widget.projectId,
        );
        if (!mounted) return;
        setState(() {
          _aiError = result.errorMessage;
          _aiStatus = result.errorMessage == null
              ? 'Kept ${result.keptCount} highlight clips'
              : null;
        });
        if (result.errorMessage == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Highlight Reel · ${result.keptCount} clips kept'),
            ),
          );
        }
        return;
      }

      final clips = project.videoClips;
      if (clips.isEmpty) {
        if (!mounted) return;
        setState(() => _aiError = 'Add a video first.');
        return;
      }
      final index = ref
          .read(selectedClipIndexProvider(widget.projectId))
          .clamp(0, clips.length - 1)
          .toInt();

      if (action == EditorAiAction.sceneCut) {
        final result = await actions.sceneCutSplit(
          projectId: widget.projectId,
          clipId: clips[index].id,
        );
        if (!mounted) return;
        setState(() {
          _aiError = result.errorMessage;
          _aiStatus = result.errorMessage == null
              ? 'Split into ${result.pieceCount} scenes'
              : null;
        });
        if (result.errorMessage == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Scene Cut · ${result.pieceCount} clips')),
          );
        }
        return;
      }

      if (action == EditorAiAction.beatSync) {
        final result = await actions.beatSyncSplit(
          projectId: widget.projectId,
          clipId: clips[index].id,
        );
        if (!mounted) return;
        setState(() {
          _aiError = result.errorMessage;
          _aiStatus = result.errorMessage == null
              ? 'Split into ${result.pieceCount} beats'
              : null;
        });
        if (result.errorMessage == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Beat Sync · ${result.pieceCount} clips')),
          );
        }
        return;
      }

      final depth = _aiSilenceDepth.clamp(0, 2);
      final result = await actions.aiCutSilence(
        projectId: widget.projectId,
        clipId: clips[index].id,
        noiseDb: switch (depth) {
          0 => -40,
          2 => -26,
          _ => -32,
        },
        minSilenceMs: switch (depth) {
          0 => 900,
          2 => 350,
          _ => 600,
        },
        silencePaddingMs: switch (depth) {
          0 => 200,
          2 => 40,
          _ => 120,
        },
      );
      if (!mounted) return;
      setState(() {
        _aiError = result.errorMessage;
        _aiStatus = result.errorMessage == null
            ? 'Kept ${result.pieceCount} talking parts'
            : null;
      });
      if (result.errorMessage == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Silence removed · ${result.pieceCount} clips')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _aiBusy = null;
          _aiProgress = 0;
        });
      }
    }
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

    final ok = await ref.read(editorActionProvider.notifier).updateCanvas(
          projectId: widget.projectId,
          canvas: draft,
        );
    if (!mounted) return;
    if (ok) {
      _clearToolDrafts();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save the canvas')),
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
    final ok = await ref.read(editorActionProvider.notifier).updateClipCrop(
          projectId: widget.projectId,
          clipId: clips[index].id,
          cropZoom: draft.zoom,
          cropOffsetX: draft.offsetX,
          cropOffsetY: draft.offsetY,
          cropAspectKey: draft.aspect.name,
          extraRotationDegrees: draft.rotationDegrees,
        );
    if (!mounted) return;
    if (ok) {
      _clearToolDrafts();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save the crop')),
      );
    }
  }

  void _onToolTap(EditorTool tool, bool available, EditorProject project) {
    if (tool == EditorTool.clip) {
      if (_videoClipActionsOpen) {
        _deselectVideoClip();
        ref.read(selectedEditorToolProvider.notifier).state = null;
      } else if (project.videoClips.isNotEmpty) {
        _openVideoClipActions(project);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add a video clip first')),
        );
        ref.read(selectedEditorToolProvider.notifier).state = null;
      }
      return;
    }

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
          _videoOpacityOpen = false;
        });
        ref.read(selectedEditorToolProvider.notifier).state = EditorTool.audio;
        return;
      }
      if (project.videoClips.isEmpty) return;
      setState(() {
        _videoSpeedOpen = true;
        _videoOpacityOpen = false;
        _videoMaskOpen = false;
        _videoPrecutOpen = false;
        _audioOpen = false;
        _audioClipSubpanel = null;
      });
      ref.read(selectedEditorToolProvider.notifier).state = EditorTool.speed;
      return;
    }

    if (tool == EditorTool.opacity) {
      if (project.videoClips.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add a video clip first')),
        );
        ref.read(selectedEditorToolProvider.notifier).state = null;
        return;
      }
      setState(() {
        _videoOpacityOpen = true;
        _videoSpeedOpen = false;
        _videoMaskOpen = false;
        _videoPrecutOpen = false;
        _audioOpen = false;
        _audioClipSubpanel = null;
      });
      ref.read(selectedEditorToolProvider.notifier).state = EditorTool.opacity;
      return;
    }

    if (tool == EditorTool.capture) {
      ref.read(selectedEditorToolProvider.notifier).state = null;
      if (project.videoClips.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add a video clip first')),
        );
        return;
      }
      unawaited(_onCapturePlayhead(project));
      return;
    }

    if (tool == EditorTool.switchFocus) {
      ref.read(selectedEditorToolProvider.notifier).state = null;
      _onSwitchFocus(project);
      return;
    }

    if (tool == EditorTool.mask) {
      if (project.videoClips.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add a video clip first')),
        );
        ref.read(selectedEditorToolProvider.notifier).state = null;
        return;
      }
      setState(() {
        _videoMaskOpen = true;
        _videoSpeedOpen = false;
        _videoOpacityOpen = false;
        _videoPrecutOpen = false;
        _audioOpen = false;
        _audioClipSubpanel = null;
      });
      ref.read(selectedEditorToolProvider.notifier).state = EditorTool.mask;
      return;
    }

    if (tool == EditorTool.precut) {
      if (project.videoClips.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add a video clip first')),
        );
        ref.read(selectedEditorToolProvider.notifier).state = null;
        return;
      }
      setState(() {
        _videoPrecutOpen = true;
        _videoMaskOpen = false;
        _videoSpeedOpen = false;
        _videoOpacityOpen = false;
        _audioOpen = false;
        _audioClipSubpanel = null;
      });
      ref.read(selectedEditorToolProvider.notifier).state = EditorTool.precut;
      return;
    }

    if (tool == EditorTool.replace) {
      ref.read(selectedEditorToolProvider.notifier).state = null;
      if (project.videoClips.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add a video clip first')),
        );
        return;
      }
      unawaited(_onReplaceClip(project));
      return;
    }

    if (tool == EditorTool.voiceEffect) {
      setState(() {
        _voiceEffectOpen = true;
        _backgroundOpen = false;
        _videoPrecutOpen = false;
        _videoMaskOpen = false;
        _videoSpeedOpen = false;
        _videoOpacityOpen = false;
        _audioOpen = false;
        _audioClipSubpanel = null;
      });
      ref.read(selectedEditorToolProvider.notifier).state =
          EditorTool.voiceEffect;
      return;
    }

    if (tool == EditorTool.background) {
      setState(() {
        _backgroundOpen = true;
        _voiceEffectOpen = false;
        _videoPrecutOpen = false;
        _videoMaskOpen = false;
        _videoSpeedOpen = false;
        _videoOpacityOpen = false;
        _audioOpen = false;
        _canvasDraft = project.canvas;
      });
      ref.read(selectedEditorToolProvider.notifier).state =
          EditorTool.background;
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

    if (tool == EditorTool.ai) {
      if (_aiOpen) {
        _clearToolDrafts();
      } else {
        _openAi();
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

    if (tool == EditorTool.volume) {
      _onSelectOriginalAudio();
      return;
    }

    if (tool == EditorTool.rotate ||
        tool == EditorTool.reverse ||
        tool == EditorTool.freeze ||
        tool == EditorTool.duplicate ||
        tool == EditorTool.stabilize) {
      if (project.videoClips.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add a video clip first')),
        );
        ref.read(selectedEditorToolProvider.notifier).state = null;
        return;
      }
      if (!_videoClipActionsOpen) {
        _openVideoClipActions(project);
      }
      final action = switch (tool) {
        EditorTool.rotate => EditorVideoClipAction.rotate,
        EditorTool.reverse => EditorVideoClipAction.reverse,
        EditorTool.freeze => EditorVideoClipAction.freeze,
        EditorTool.duplicate => EditorVideoClipAction.duplicate,
        EditorTool.stabilize => EditorVideoClipAction.stabilize,
        _ => EditorVideoClipAction.rotate,
      };
      unawaited(
        _onVideoClipAction(action: action, project: project),
      );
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

  /// Anchors the live take at the playhead the moment recording starts.
  void _onRecordStarted(EditorProject project) {
    _recordOriginTimelineMs = _playheadTimelineMs(project);
    ref.read(liveVoiceRecordingProvider.notifier).state = LiveVoiceRecording(
      startMs: _recordOriginTimelineMs,
      elapsedMs: 0,
    );
    ref.read(audioLanesExpandedProvider.notifier).state = true;
  }

  void _onRecordTick(EditorProject project, int elapsedMs) {
    final live = ref.read(liveVoiceRecordingProvider);
    ref.read(liveVoiceRecordingProvider.notifier).state =
        (live ?? LiveVoiceRecording(startMs: _recordOriginTimelineMs, elapsedMs: 0))
            .copyWith(elapsedMs: elapsedMs);
    unawaited(
      ref.read(editorPlaybackProvider.notifier).seekPlayheadToTimelineMs(
            clips: project.videoClips,
            timelineMs: _recordOriginTimelineMs + elapsedMs,
          ),
    );
  }

  void _onRecordStopped(int elapsedMs) {
    final live = ref.read(liveVoiceRecordingProvider);
    if (live == null) return;
    ref.read(liveVoiceRecordingProvider.notifier).state =
        live.copyWith(elapsedMs: elapsedMs, stopped: true);
  }

  void _clearLiveVoiceRecording() {
    ref.read(liveVoiceRecordingProvider.notifier).state = null;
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
      case EditorAudioClipAction.beat:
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
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.clip;
  }

  void _openVideoClipActions(EditorProject project) {
    _clearToolDrafts();
    if (!mounted) return;
    final clips = project.videoClips;
    if (clips.isEmpty) return;
    final index = ref
        .read(selectedClipIndexProvider(widget.projectId))
        .clamp(0, clips.length - 1);
    ref.read(selectedClipIndexProvider(widget.projectId).notifier).state =
        index;
    setState(() => _videoClipActionsOpen = true);
    ref.read(selectedEditorToolProvider.notifier).state = EditorTool.clip;
  }

  void _deselectVideoClip() {
    setState(() {
      _videoClipActionsOpen = false;
      _videoClipSubpanel = null;
      _chromaDraft = null;
    });
    if (ref.read(selectedEditorToolProvider) == EditorTool.clip) {
      ref.read(selectedEditorToolProvider.notifier).state = null;
    }
  }

  Future<void> _commitClipChromaKey({
    required String clipId,
    required ChromaKeyState next,
  }) async {
    setState(() => _chromaDraft = next);
    await ref.read(editorActionProvider.notifier).updateClipChromaKey(
          projectId: widget.projectId,
          clipId: clipId,
          chromaKey: next,
        );
    if (mounted) setState(() => _chromaDraft = null);
  }


  void _onSwitchFocus(EditorProject project) {
    final pipId = ref.read(selectedPipLayerIdProvider(widget.projectId));
    final messenger = ScaffoldMessenger.of(context);

    if (pipId != null) {
      ref.read(selectedPipLayerIdProvider(widget.projectId).notifier).state =
          null;
      _clearToolDrafts();
      if (project.videoClips.isNotEmpty) {
        _openVideoClipActions(project);
      }
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Switched to Main'),
          duration: Duration(seconds: 1),
        ),
      );
      return;
    }

    if (project.pipLayers.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Add a PIP first')),
      );
      return;
    }

    final playhead = _playheadTimelineMs(project);
    PipLayer? underPlayhead;
    for (final layer in project.pipLayers) {
      final start = layer.timelineStartMs;
      final end = start + layer.visibleDurationMs;
      if (playhead >= start && playhead <= end) {
        underPlayhead = layer;
        break;
      }
    }
    final target = underPlayhead ?? project.pipLayers.first;
    ref.read(selectedPipLayerIdProvider(widget.projectId).notifier).state =
        target.id;
    ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(selectedTextLayerIdProvider(widget.projectId).notifier).state =
        null;
    ref.read(selectedStickerLayerIdProvider(widget.projectId).notifier).state =
        null;
    _openPip();
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Switched to PIP'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  Future<void> _onReplaceClip(EditorProject project) async {
    final clips = project.videoClips;
    if (clips.isEmpty) return;
    final index = ref
        .read(selectedClipIndexProvider(project.id))
        .clamp(0, clips.length - 1);
    final messenger = ScaffoldMessenger.of(context);
    final ok = await ref.read(editorActionProvider.notifier).replaceVideoClipSource(
          projectId: widget.projectId,
          clipId: clips[index].id,
          context: context,
        );
    if (!mounted) return;
    if (ok) {
      try {
        ref.read(editorPlaybackProvider.notifier).recoverPlayback();
      } catch (_) {}
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(ok ? 'Clip replaced' : 'Could not replace clip'),
      ),
    );
  }

  Future<void> _onCapturePlayhead(EditorProject project) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Capturing frame…'),
        duration: Duration(seconds: 1),
      ),
    );
    final ok = await ref.read(editorActionProvider.notifier).capturePlayheadToAlbum(
          projectId: widget.projectId,
          timelineMs: _playheadTimelineMs(project),
        );
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Captured and saved to album'
              : 'Could not capture this frame',
        ),
      ),
    );
  }

  Future<void> _onVideoClipStabilizeLevel({
    required StabilizeLevel level,
    required EditorProject project,
  }) async {
    final clips = project.videoClips;
    if (clips.isEmpty || _stabilizeBusy) return;
    final index = ref
        .read(selectedClipIndexProvider(project.id))
        .clamp(0, clips.length - 1);
    final clip = clips[index];
    final current = clip.stabilize
        ? StabilizeLevelX.fromName(clip.stabilizeLevel)
        : StabilizeLevel.original;
    if (current == level &&
        (!level.isOn || clip.hasActiveStabilize)) {
      return;
    }

    setState(() => _stabilizeBusy = true);
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          level.isOn ? 'Stabilizing · ${level.label}…' : 'Turning stabilize off…',
        ),
        duration: const Duration(seconds: 3),
      ),
    );
    final ok = await ref.read(editorActionProvider.notifier).setVideoClipStabilizeLevel(
          projectId: widget.projectId,
          clipId: clip.id,
          level: level,
        );
    if (mounted) {
      setState(() => _stabilizeBusy = false);
      try {
        ref.read(editorPlaybackProvider.notifier).recoverPlayback();
      } catch (_) {}
    }
    if (!mounted) return;
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not stabilize this clip.')),
      );
    }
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
      case EditorVideoClipAction.cutout:
        setState(() {
          _videoClipSubpanel = EditorVideoClipAction.cutout;
          _chromaDraft = null;
        });
      case EditorVideoClipAction.personCutout:
        final enabled = !clip.personCutout;
        setState(() => _personCutoutBusy = true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              enabled ? 'Removing person background…' : 'Turning Person BG off…',
            ),
          ),
        );
        final result = await actions.setPersonCutout(
          projectId: widget.projectId,
          clipId: clip.id,
          enabled: enabled,
        );
        if (!mounted) return;
        setState(() => _personCutoutBusy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.success
                  ? (enabled
                      ? 'Person BG removed (ML bake ready)'
                      : 'Person BG remove off')
                  : (result.errorMessage ?? 'Could not toggle person cutout'),
            ),
          ),
        );
      case EditorVideoClipAction.magicErase:
        if (clip.magicErase) {
          final off = await actions.clearMagicErase(
            projectId: widget.projectId,
            clipId: clip.id,
          );
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                off.success
                    ? 'Magic Erase off'
                    : (off.errorMessage ?? 'Could not turn erase off'),
              ),
            ),
          );
          break;
        }
        final existing = clip.magicEraseCachePath?.trim();
        if (existing != null && existing.isNotEmpty) {
          final on = await actions.reenableMagicErase(
            projectId: widget.projectId,
            clipId: clip.id,
          );
          if (!mounted) return;
          if (on.success) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Magic Erase on')),
            );
            break;
          }
        }
        setState(() => _magicEraseBusy = true);
        try {
          final frame = await VideoMagicEraseProcessor.extractBrushFrame(
            sourcePath: clip.sourcePath,
            trimStartMs: clip.trimStartMs,
            trimEndMs: clip.effectiveTrimEndMs,
          );
          if (!mounted) return;
          setState(() {
            _magicEraseBusy = false;
            _magicEraseBrushOpen = true;
            _magicEraseFramePath = frame;
            _magicEraseClipId = clip.id;
            _videoClipSubpanel = EditorVideoClipAction.magicErase;
          });
        } catch (_) {
          if (!mounted) return;
          setState(() => _magicEraseBusy = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not open Magic Erase brush')),
          );
        }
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
      case EditorVideoClipAction.reframe:
        setState(() => _reframeBusy = true);
        final reframeMessenger = ScaffoldMessenger.of(context);
        reframeMessenger.showSnackBar(
          const SnackBar(
            content: Text('Looking for a face…'),
            duration: Duration(seconds: 2),
          ),
        );
        final result = await actions.autoReframeClip(
          projectId: widget.projectId,
          clipId: clip.id,
        );
        if (mounted) setState(() => _reframeBusy = false);
        if (!mounted) return;
        reframeMessenger.showSnackBar(
          SnackBar(
            content: Text(
              result.success
                  ? 'Reframed to keep the face centered.'
                  : result.errorMessage ?? 'Could not auto-reframe this clip.',
            ),
          ),
        );
      case EditorVideoClipAction.privacyBlur:
        setState(() => _privacyBlurBusy = true);
        final blurMessenger = ScaffoldMessenger.of(context);
        blurMessenger.showSnackBar(
          SnackBar(
            content: Text(
              clip.privacyBlur ? 'Turning blur off…' : 'Applying privacy blur…',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
        final blurOk = await actions.toggleVideoClipPrivacyBlur(
          projectId: widget.projectId,
          clipId: clip.id,
        );
        if (mounted) setState(() => _privacyBlurBusy = false);
        if (!mounted) return;
        if (!blurOk) {
          blurMessenger.showSnackBar(
            const SnackBar(content: Text('Could not apply privacy blur.')),
          );
        }
      case EditorVideoClipAction.stabilize:
        setState(() => _videoClipSubpanel = EditorVideoClipAction.stabilize);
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
      case EditorVideoClipAction.freeze:
        setState(() => _freezeBusy = true);
        String? errorMessage;
        try {
          errorMessage = await actions.addFreezeFrame(
            projectId: widget.projectId,
            clipId: clip.id,
            playheadTimelineMs: _playheadTimelineMs(project),
          );
        } catch (_) {
          errorMessage = 'Could not create the freeze frame.';
        } finally {
          if (mounted) setState(() => _freezeBusy = false);
        }
        if (!mounted) return;
        if (errorMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(errorMessage)),
          );
        }
      case EditorVideoClipAction.toggleBroll:
        final ok = await actions.toggleClipBrollLane(
          projectId: widget.projectId,
          clipId: clip.id,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? (clip.isBroll
                      ? 'Moved back to main lane'
                      : 'Moved to B-roll lane')
                  : 'Keep at least one clip on the main lane',
            ),
          ),
        );
      case EditorVideoClipAction.addKeyframe:
        setState(() {
          _videoClipSubpanel = EditorVideoClipAction.addKeyframe;
          _keyframeOpacityDraft = clip.opacity;
        });
      case EditorVideoClipAction.addMarker:
        final playhead = _playheadTimelineMs(project);
        final localMs = (playhead - clip.timelineStartMs)
            .clamp(0, clip.visibleDurationMs);
        final ok = await actions.addClipMarker(
          projectId: widget.projectId,
          clipId: clip.id,
          localMs: localMs,
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ok
                  ? 'Marker added at ${formatPreciseDurationMs(localMs)}'
                  : 'Could not add marker',
            ),
          ),
        );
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

  /// Whether the dock must fill a fixed height (catalog / grid panels).
  /// Compact docks size to panel + timeline content instead.
  bool _dockFillsHeight({
    required bool stickerMode,
    required bool filterMode,
    required bool effectMode,
    required bool pipMode,
    required bool hasPipSelection,
  }) {
    return _textAnimationOpen ||
        _stickerTransformOpen ||
        _stickerAnimationOpen ||
        (_stickerBrowserOpen && stickerMode) ||
        filterMode ||
        effectMode ||
        (pipMode && hasPipSelection);
  }

  /// Max (or fill) height for the bottom dock — screen fractions only.
  /// Absolute px floors/ceilings removed so small & tall phones stay consistent.
  double _dockMaxHeight({
    required BuildContext context,
    required BoxConstraints constraints,
    required bool textMode,
    required bool stickerMode,
    required bool audioMode,
    required bool audioClipMode,
    required bool pipMode,
    required bool volumeMode,
    required bool extractMode,
    required bool recordMode,
    required bool filterMode,
    required bool effectMode,
    required bool aiMode,
    required bool hasPipSelection,
  }) {
    final h = constraints.maxHeight;

    // Compact chrome — match scaled panel design height (no timeline under).
    if (_textStyleOpen) return editorScaled(context, 162);
    if (_textTransformOpen) return editorScaled(context, 176);
    if (_introOutroOpen) return editorScaled(context, 248);

    // Catalogs: ~half the editor column (preview keeps the rest).
    if (_textAnimationOpen) return editorFracHeight(h, 0.48, minFrac: 0.38, maxFrac: 0.55);
    if (_stickerBrowserOpen && stickerMode) {
      return editorFracHeight(h, 0.48, minFrac: 0.38, maxFrac: 0.55);
    }
    if (_stickerAnimationOpen || _stickerTransformOpen) {
      return editorFracHeight(h, 0.45, minFrac: 0.36, maxFrac: 0.52);
    }
    if (filterMode) {
      // Filter needs TabBar + pack chips + thumbs + intensity + LUT — 0.30
      // left the Expanded filter ListView at ~0 height (chips "missing").
      return editorFracHeight(h, 0.46, minFrac: 0.40, maxFrac: 0.52);
    }
    if (effectMode) {
      // Compact: header + pills + square thumbs (~1/3 of editor column).
      return editorFracHeight(h, 0.30, minFrac: 0.24, maxFrac: 0.36);
    }
    if (aiMode) {
      // AI panel scrolls internally and needs comfortable room on compact phones.
      return editorFracHeight(h, 0.44, minFrac: 0.36, maxFrac: 0.52);
    }
    if (pipMode && hasPipSelection) {
      // Panel fills + scrolls; timeline keeps a share — screen fraction only.
      return editorFracHeight(h, 0.48, minFrac: 0.40, maxFrac: 0.55);
    }

    // Audio work needs three stacked lanes under the filmstrip — a compact
    // dock squeezes every lane into an unreadable strip.
    if (audioMode || audioClipMode || volumeMode || extractMode || recordMode) {
      return editorFracHeight(h, 0.42, minFrac: 0.34, maxFrac: 0.48);
    }

    // Compact docks size to content; keep preview dominant.
    return editorFracHeight(h, 0.34, minFrac: 0.22, maxFrac: 0.40);
  }

  /// Fill catalogs get a fixed height; compact docks only get a max cap.
  Widget _wrapDockHeight({
    required bool fill,
    required double height,
    required Widget child,
  }) {
    if (fill) {
      return SizedBox(height: height, child: child);
    }
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: height),
      child: child,
    );
  }

  Widget _videoClipDock({
    required EditorProject project,
    required bool isImporting,
  }) {
    final clips = project.videoClips;
    final expandedAudioLanes = ref.watch(audioLanesExpandedProvider);
    final showTimelineAudio = _audioOpen ||
        project.audioTracks.isNotEmpty ||
        expandedAudioLanes;
    final index = ref
        .watch(selectedClipIndexProvider(project.id))
        .clamp(0, math.max(0, clips.length - 1))
        .toInt();
    final selected = clips.isEmpty ? null : clips[index];
    final rotateOpen = _videoClipSubpanel == EditorVideoClipAction.rotate;
    final stabilizeOpen =
        _videoClipSubpanel == EditorVideoClipAction.stabilize;
    final cutoutOpen = _videoClipSubpanel == EditorVideoClipAction.cutout;
    final magicEraseOpen =
        _videoClipSubpanel == EditorVideoClipAction.magicErase &&
            _magicEraseBrushOpen &&
            _magicEraseFramePath != null;
    final keyframeOpen =
        _videoClipSubpanel == EditorVideoClipAction.addKeyframe;
    final Widget clipPanel;
    if (rotateOpen && selected != null) {
      clipPanel = EditorVideoClipRotatePanel(
        flipHorizontal: selected.flipHorizontal,
        rotationDegrees: selected.rotation,
        onConfirm: _deselectVideoClip,
        onBack: () => setState(() => _videoClipSubpanel = null),
        onAction: (action) => unawaited(
          _onVideoClipRotateAction(action: action, project: project),
        ),
      );
    } else if (stabilizeOpen && selected != null) {
      final level = selected.stabilize
          ? StabilizeLevelX.fromName(selected.stabilizeLevel)
          : StabilizeLevel.original;
      clipPanel = EditorVideoClipStabilizePanel(
        level: level,
        busy: _stabilizeBusy,
        onConfirm: _deselectVideoClip,
        onBack: () => setState(() => _videoClipSubpanel = null),
        onLevelSelected: (next) => unawaited(
          _onVideoClipStabilizeLevel(level: next, project: project),
        ),
      );
    } else if (cutoutOpen && selected != null) {
      clipPanel = EditorChromaPanel(
        value: _chromaDraft ?? selected.chromaKey,
        showFillColor: true,
        onChanged: (next) => setState(() => _chromaDraft = next),
        onCommitted: (next) => unawaited(
          _commitClipChromaKey(clipId: selected.id, next: next),
        ),
        onConfirm: _deselectVideoClip,
        onBack: () => setState(() {
          _videoClipSubpanel = null;
          _chromaDraft = null;
        }),
      );
    } else if (magicEraseOpen) {
      final framePath = _magicEraseFramePath!;
      final eraseClipId = _magicEraseClipId ?? selected?.id;
      clipPanel = EditorMagicErasePanel(
        framePath: framePath,
        busy: _magicEraseBusy,
        onBack: () {
          if (_magicEraseBusy) return;
          setState(() {
            _magicEraseBrushOpen = false;
            _magicEraseFramePath = null;
            _magicEraseClipId = null;
            _videoClipSubpanel = null;
          });
        },
        onConfirm: (strokes) async {
          if (eraseClipId == null || strokes.isEmpty) return;
          setState(() => _magicEraseBusy = true);
          final result =
              await ref.read(editorActionProvider.notifier).bakeMagicErase(
                    projectId: widget.projectId,
                    clipId: eraseClipId,
                    strokes: strokes,
                  );
          if (!mounted) return;
          setState(() {
            _magicEraseBusy = false;
            if (result.success) {
              _magicEraseBrushOpen = false;
              _magicEraseFramePath = null;
              _magicEraseClipId = null;
              _videoClipSubpanel = null;
            }
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                result.success
                    ? 'Magic Erase baked — play to preview'
                    : (result.errorMessage ?? 'Magic Erase failed'),
              ),
            ),
          );
        },
      );
    } else if (keyframeOpen && selected != null) {
      clipPanel = EditorVideoClipKeyframePanel(
        opacity: _keyframeOpacityDraft,
        keyframeCount: selected.keyframes.length,
        onOpacityChanged: (value) {
          setState(() => _keyframeOpacityDraft = value);
          unawaited(
            ref.read(editorActionProvider.notifier).updateClipOpacity(
                  projectId: widget.projectId,
                  clipId: selected.id,
                  opacity: value,
                ),
          );
        },
        onAddKeyframe: () async {
          final playhead = _playheadTimelineMs(project);
          final local = (playhead - selected.timelineStartMs)
              .clamp(0, selected.visibleDurationMs);
          final ok = await ref.read(editorActionProvider.notifier).addClipKeyframe(
                projectId: widget.projectId,
                clipId: selected.id,
                localMs: local,
                opacity: _keyframeOpacityDraft,
              );
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ok
                    ? 'Keyframe saved · ${(_keyframeOpacityDraft * 100).round()}%'
                    : 'Could not save keyframe',
              ),
            ),
          );
        },
        onConfirm: _deselectVideoClip,
        onBack: () => setState(() => _videoClipSubpanel = null),
      );
    } else {
      clipPanel = EditorVideoClipPanel(
        onConfirm: _deselectVideoClip,
        canDelete: clips.isNotEmpty,
        reversed: selected?.reversed ?? false,
        reverseBusy: _reverseBusy,
        rotateSelected: rotateOpen,
        cutoutSelected: cutoutOpen,
        cutoutActive: selected?.chromaKey.isActive ?? false,
        personCutout: selected?.personCutout ?? false,
        personCutoutBusy: _personCutoutBusy,
        magicErase: selected?.magicErase ?? false,
        magicEraseBusy: _magicEraseBusy,
        freezeBusy: _freezeBusy,
        reframeBusy: _reframeBusy,
        privacyBlur: selected?.privacyBlur ?? false,
        privacyBlurBusy: _privacyBlurBusy,
        stabilize: selected?.stabilize ?? false,
        stabilizeBusy: _stabilizeBusy,
        isBroll: selected?.isBroll ?? false,
        keyframeCount: selected?.keyframes.length ?? 0,
        onAction: (action) => unawaited(
          _onVideoClipAction(action: action, project: project),
        ),
      );
    }
    return EditorDockColumn(
      key: const ValueKey('video-clip-dock'),
      panel: clipPanel,
      timeline: EditorTimelineDock(
        projectId: project.id,
        clips: clips,
        audioTracks: project.audioTracks,
        textLayers: project.textLayers,
        stickerLayers: project.stickerLayers,
        isAdding: isImporting,
        onAddMedia: _importVideos,
        onSelectOriginalAudio: _onSelectOriginalAudio,
        onVideoClipTap: _onVideoClipTap,
        showAudioLanes: showTimelineAudio,
        textTrimMode: false,
      ),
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

  void _scheduleMixUpdate(VoidCallback save) {
    _mixDebounce?.cancel();
    _flushMix = save;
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
    void save() {
      unawaited(
        ref.read(editorActionProvider.notifier).updateClipFilterState(
              projectId: widget.projectId,
              clipId: clipId,
              filter: filter,
            ),
      );
    }

    _flushFilter = save;
    _filterDebounce = Timer(const Duration(milliseconds: 120), save);
  }

  void _openText() {
    // InShot: Text tool opens the options strip. Add Text is an explicit action.
    setState(() {
      _canvasDraft = null;
      _cropDraft = null;
      _audioOpen = false;
      _volumeOpen = false;
      _recordOpen = false;
      _stickerOpen = false;
      _stickerBrowserOpen = false;
      _textOpen = true;
      _textSelected = EditorTextAction.style;
      _textStyleOpen = false;
      _textTransformOpen = false;
      _textAnimationOpen = false;
      _introOutroOpen = false;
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
    // InShot: Sticker tool opens controls first; Add/Emoji/GIF opens the browser.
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
      _stickerBrowserOpen = false;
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
      _videoOpacityOpen = false;
      _videoMaskOpen = false;
      _videoPrecutOpen = false;
      _voiceEffectOpen = false;
      _backgroundOpen = false;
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
          // Composer toolbar shortcuts → open matching panel.
          setState(() {
            _textOpen = true;
            _textStyleOpen = result.openStyle;
            _textAnimationOpen = result.openAnimation;
            _textTransformOpen = false;
            if (result.openFonts) {
              _textStyleOpen = true;
            }
          });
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

    if (action == EditorTextAction.introOutro) {
      setState(() {
        _introOutroOpen = true;
        _textStyleOpen = false;
        _textTransformOpen = false;
        _textAnimationOpen = false;
      });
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
    void save() {
      if (!mounted) return;
      final live = ref.read(liveStickerTimelineLayerProvider) ?? updated;
      unawaited(_commitStickerAppearance(live));
    }

    _flushSticker = save;
    _stickerDebounce = Timer(const Duration(milliseconds: 120), save);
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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: EditorTextAnimationPanel(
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
      _discardLiveTextDraft(selectedId);
      setState(() => _textStyleOpen = false);
    }

    Future<void> onConfirm() async {
      await _commitLiveTextDraft(selectedId);
      if (!mounted) return;
      setState(() => _textStyleOpen = false);
    }

    // Keep edits on liveTextLayer until ✓ (avoids disk save lag per tap).
    if (live == null || live.id != selectedId) {
      _afterBuild(() {
        if (!mounted) return;
        final current = ref.read(liveTextLayerProvider);
        if (current?.id == selectedId) return;
        ref.read(liveTextLayerProvider.notifier).state = layer;
      });
    }

    return Column(
      key: const ValueKey('text-style-dock'),
      mainAxisSize: MainAxisSize.min,
      children: [
        EditorTextStylePanel(
          layer: layer,
          onConfirm: () => unawaited(onConfirm()),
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
      _discardLiveTextDraft(selectedId);
      setState(() => _textTransformOpen = false);
    }

    Future<void> onConfirm() async {
      await _commitLiveTextDraft(selectedId);
      if (!mounted) return;
      setState(() => _textTransformOpen = false);
    }

    if (live == null || live.id != selectedId) {
      _afterBuild(() {
        if (!mounted) return;
        final current = ref.read(liveTextLayerProvider);
        if (current?.id == selectedId) return;
        ref.read(liveTextLayerProvider.notifier).state = layer;
      });
    }

    return Column(
      key: const ValueKey('text-transform-dock'),
      mainAxisSize: MainAxisSize.min,
      children: [
        EditorTextTransformPanel(
          layer: layer,
          onConfirm: () => unawaited(onConfirm()),
          onBack: onBack,
          onX: (value) => _updateTextTransform(x: value),
          onY: (value) => _updateTextTransform(y: value),
          onScale: (value) => _updateTextTransform(scale: value),
          onRotation: (value) => _updateTextTransform(rotation: value),
          onOpacity: (value) => _updateTextTransform(opacity: value),
          trackClipOptions: [
            for (var i = 0; i < project.videoClips.length; i++)
              (
                id: project.videoClips[i].id,
                label: 'Clip ${i + 1}',
              ),
          ],
          onTrackClip: (clipId) {
            unawaited(
              ref.read(editorActionProvider.notifier).setTextLayerMotionTrack(
                    projectId: widget.projectId,
                    layerId: layer.id,
                    trackClipId: clipId,
                  ),
            );
          },
          poseTrackBusy: _poseTrackBusy,
          onPoseTrackTarget: (target) {
            unawaited(_applyTextPoseTrack(layerId: layer.id, target: target));
          },
        ),
      ],
    );
  }

  Future<void> _applyTextPoseTrack({
    required String layerId,
    required String? target,
  }) async {
    if (_poseTrackBusy) return;
    if (target == null) {
      await ref.read(editorActionProvider.notifier).setTextLayerMotionTrack(
            projectId: widget.projectId,
            layerId: layerId,
            trackClipId: null,
          );
      return;
    }
    setState(() => _poseTrackBusy = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(content: Text('Tracking $target…')),
    );
    final result =
        await ref.read(editorActionProvider.notifier).bakeTextLayerPoseTrack(
              projectId: widget.projectId,
              layerId: layerId,
              target: target,
            );
    if (!mounted) return;
    setState(() => _poseTrackBusy = false);
    if (result.success) {
      final live = ref.read(liveTextLayerProvider);
      if (live?.id == layerId) {
        ref.read(liveTextLayerProvider.notifier).state = null;
      }
    }
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          result.success
              ? 'Motion track ready — play to preview.'
              : (result.errorMessage ?? 'Motion track failed.'),
        ),
      ),
    );
  }

  Future<void> _applyStickerPoseTrack({
    required String layerId,
    required String? target,
  }) async {
    if (_poseTrackBusy) return;
    if (target == null) {
      await ref.read(editorActionProvider.notifier).setStickerLayerMotionTrack(
            projectId: widget.projectId,
            layerId: layerId,
            trackClipId: null,
          );
      return;
    }
    setState(() => _poseTrackBusy = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(
      SnackBar(content: Text('Tracking $target…')),
    );
    final result = await ref
        .read(editorActionProvider.notifier)
        .bakeStickerLayerPoseTrack(
          projectId: widget.projectId,
          layerId: layerId,
          target: target,
        );
    if (!mounted) return;
    setState(() => _poseTrackBusy = false);
    if (result.success) {
      final live = ref.read(liveStickerTimelineLayerProvider);
      if (live?.id == layerId) {
        ref.read(liveStickerTimelineLayerProvider.notifier).state = null;
      }
    }
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          result.success
              ? 'Motion track ready — play to preview.'
              : (result.errorMessage ?? 'Motion track failed.'),
        ),
      ),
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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: EditorTextAnimationPanel(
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

  void _discardLiveTextDraft(String layerId) {
    _textDebounce?.cancel();
    final live = ref.read(liveTextLayerProvider);
    if (live?.id == layerId) {
      ref.read(liveTextLayerProvider.notifier).state = null;
    }
  }

  Future<void> _commitLiveTextDraft(String layerId) async {
    _textDebounce?.cancel();
    final draft = ref.read(liveTextLayerProvider) ??
        _resolveSelectedTextLayer(layerId);
    if (draft == null) return;
    await ref.read(editorActionProvider.notifier).updateTextLayerComplete(
          projectId: widget.projectId,
          layer: draft,
        );
    if (!mounted) return;
    ref
        .read(recentTextStylesProvider.notifier)
        .remember(TextStyleSnapshot.fromLayer(draft));
    if (ref.read(liveTextLayerProvider)?.id == layerId) {
      ref.read(liveTextLayerProvider.notifier).state = null;
    }
  }

  void _scheduleTextCommit(TextLayer updated) {
    _previewTextLayer(updated);
    _textDebounce?.cancel();
    Future<void> save() async {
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
    }

    _flushText = () => unawaited(save());
    _textDebounce = Timer(const Duration(milliseconds: 120), save);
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

    _previewTextLayer(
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

    if (alignment != null && alignment == current.alignment) return;

    // Alignment is screen-relative: snap X so left/center/right match the canvas.
    final snapX = alignment == null
        ? null
        : switch (alignment) {
            'left' => -0.82,
            'right' => 0.82,
            _ => 0.0,
          };

    _previewTextLayer(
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
        x: snapX ?? current.x,
      ),
    );
  }

  /// Beat positions for [track] as timeline milliseconds.
  ///
  /// Detection runs on the whole source file, so results are narrowed to the
  /// clip's trim window and then scaled by its playback speed.
  List<int> _beatTimelineMs(AudioTrack track, BeatAnalysis analysis) {
    if (analysis.isEmpty) return const [];
    final inWindow = beatsInWindow(
      beatMs: analysis.beatMs,
      fromMs: track.trimStartMs,
      toMs: track.effectiveTrimEndMs,
    );
    final speed = track.speed <= 0 ? 1.0 : track.speed;
    return [
      for (final offset in inWindow)
        track.timelineStartMs + (offset / speed).round(),
    ];
  }

  Widget _beatPanel({required AudioTrack track}) {
    final committed = ref.watch(beatSensitivityProvider(track.id));
    final analysisAsync = ref.watch(
      beatAnalysisProvider(
        BeatAnalysisKey(path: track.sourcePath, sensitivity: committed),
      ),
    );
    final analysis = analysisAsync.valueOrNull;
    final beats = analysis == null
        ? const <int>[]
        : _beatTimelineMs(track, analysis);

    return EditorAudioClipBeatPanel(
      sensitivity: _beatSensitivity ?? committed,
      loading: analysisAsync.isLoading,
      analysis: analysis,
      beatsInClip: beats.length,
      syncing: _beatSyncing,
      errorMessage: analysisAsync.hasError ? 'Could not read this audio.' : null,
      onSensitivityPreview: (value) =>
          setState(() => _beatSensitivity = value),
      onSensitivityCommit: (value) {
        setState(() => _beatSensitivity = null);
        // Quantise so small drags reuse a cached analysis.
        final snapped = (value * 10).round() / 10;
        ref.read(beatSensitivityProvider(track.id).notifier).state = snapped;
      },
      onConfirm: _deselectAudioClip,
      onBack: () => setState(() => _audioClipSubpanel = null),
      onSyncCuts: () => unawaited(_syncCutsToBeat(beats)),
      onRetry: () {
        // Drop the cached peaks too, or the retry replays the same failure.
        ref.read(waveformRepositoryProvider).clearCache();
        ref.invalidate(sourceWaveformProvider(track.sourcePath));
        ref.invalidate(
          beatAnalysisProvider(
            BeatAnalysisKey(path: track.sourcePath, sensitivity: committed),
          ),
        );
      },
    );
  }

  Future<void> _syncCutsToBeat(List<int> beatTimelineMs) async {
    if (_beatSyncing || beatTimelineMs.isEmpty) return;
    setState(() => _beatSyncing = true);
    try {
      final result =
          await ref.read(editorActionProvider.notifier).syncCutsToBeat(
                projectId: widget.projectId,
                beatTimelineMs: beatTimelineMs,
              );
      if (!mounted) return;
      final message = result.errorMessage ?? '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.cutCount > 0
                ? 'Cut on ${result.cutCount} beats'
                    '${message.isEmpty ? '' : ' · $message'}'
                : message.isEmpty ? 'Nothing to cut' : message,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _beatSyncing = false);
    }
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
          onVoiceEnhance: (enabled) {
            unawaited(
              actions.updateAudioTrack(
                projectId: widget.projectId,
                trackId: track.id,
                voiceEnhance: enabled,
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
          onMidPreview: (v) {
            _scheduleMixUpdate(() {
              unawaited(
                actions.updateAudioTrack(
                  projectId: widget.projectId,
                  trackId: track.id,
                  midBoost: v,
                ),
              );
            });
          },
          onMidCommit: (v) {
            _mixDebounce?.cancel();
            unawaited(
              actions.updateAudioTrack(
                projectId: widget.projectId,
                trackId: track.id,
                midBoost: v,
              ),
            );
          },
          onTreblePreview: (v) {
            _scheduleMixUpdate(() {
              unawaited(
                actions.updateAudioTrack(
                  projectId: widget.projectId,
                  trackId: track.id,
                  trebleBoost: v,
                ),
              );
            });
          },
          onTrebleCommit: (v) {
            _mixDebounce?.cancel();
            unawaited(
              actions.updateAudioTrack(
                projectId: widget.projectId,
                trackId: track.id,
                trebleBoost: v,
              ),
            );
          },
          onLoudness: (v) {
            _mixDebounce?.cancel();
            unawaited(
              actions.updateAudioTrack(
                projectId: widget.projectId,
                trackId: track.id,
                loudnessNormalize: v,
              ),
            );
          },
          onVoicePreset: (preset) {
            _mixDebounce?.cancel();
            unawaited(
              actions.updateAudioTrack(
                projectId: widget.projectId,
                trackId: track.id,
                pitchSemitones: preset.pitchSemitones,
                voiceEffect: preset.id,
              ),
            );
          },
        ),
      EditorAudioClipAction.beat => _beatPanel(track: track),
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

    return EditorDockColumn(
      key: const ValueKey('audio-clip-dock'),
      panelFlex: 2,
      timelineFlex: 3,
      panel: panel,
      timeline: EditorTimelineDock(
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
        audioBeatMode: _audioClipSubpanel == EditorAudioClipAction.beat,
        textTrimMode: false,
      ),
    );
  }

  String _toolLabel(EditorTool tool) {
    return switch (tool) {
      EditorTool.edit => 'Crop',
      EditorTool.clip => 'Clip',
      EditorTool.canvas => 'Canvas',
      EditorTool.audio => 'Audio',
      EditorTool.sticker => 'Sticker',
      EditorTool.text => 'Text',
      EditorTool.effect => 'Effect',
      EditorTool.filter => 'Filter',
      EditorTool.pip => 'PIP',
      EditorTool.speed => 'Speed',
      EditorTool.volume => 'Volume',
      EditorTool.rotate => 'Rotate',
      EditorTool.reverse => 'Reverse',
      EditorTool.freeze => 'Freeze',
      EditorTool.duplicate => 'Duplicate',
      EditorTool.stabilize => 'Stabilizer',
      EditorTool.opacity => 'Opacity',
      EditorTool.capture => 'Capture',
      EditorTool.switchFocus => 'Switch',
      EditorTool.mask => 'Mask',
      EditorTool.precut => 'Precut',
      EditorTool.replace => 'Replace',
      EditorTool.voiceEffect => 'Voice Effect',
      EditorTool.background => 'Background',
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
    final projectAsync = ref.watch(editorProjectProvider(widget.projectId));
    final isImporting = ref.watch(
      editorActionProvider.select((s) => s.isLoading),
    );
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
    final opacityMode =
        selectedTool == EditorTool.opacity && _videoOpacityOpen;
    final maskMode = selectedTool == EditorTool.mask && _videoMaskOpen;
    final precutMode = selectedTool == EditorTool.precut && _videoPrecutOpen;
    final voiceEffectMode =
        selectedTool == EditorTool.voiceEffect && _voiceEffectOpen;
    final backgroundMode =
        selectedTool == EditorTool.background && _backgroundOpen;
    final aiMode = selectedTool == EditorTool.ai && _aiOpen;
    final textSubPanelOpen = _textStyleOpen ||
        _textTransformOpen ||
        _textAnimationOpen ||
        _introOutroOpen;
    final toolMode = canvasMode ||
        cropMode ||
        audioMode ||
        textMode ||
        stickerMode ||
        pipMode ||
        filterMode ||
        effectMode ||
        transitionMode ||
        speedMode ||
        opacityMode ||
        maskMode ||
        precutMode ||
        voiceEffectMode ||
        backgroundMode ||
        aiMode;
    final gestureMode = canvasMode || cropMode;

    ref.listen<String?>(selectedTextLayerIdProvider(widget.projectId),
        (prev, next) {
      if (next == null || next == prev) return;
      _afterBuild(() {
        if (!mounted) return;
        // Persist any in-progress draft for the previous text before switch.
        final live = ref.read(liveTextLayerProvider);
        if (live != null && live.id != next) {
          unawaited(_commitLiveTextDraft(live.id));
        }
        // Clear audio so audioClipMode does not outrank the text dock.
        ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
            null;
        ref
            .read(selectedOriginalAudioProvider(widget.projectId).notifier)
            .state = false;
        ref.read(audioLanesExpandedProvider.notifier).state = false;
        // Canvas tap → Text options for the newly selected layer.
        // Close style/transform so we don't keep editing the old layer's draft.
        setState(() {
          _textOpen = true;
          _textStyleOpen = false;
          _textTransformOpen = false;
          _textAnimationOpen = false;
          _introOutroOpen = false;
          _stickerOpen = false;
          _stickerBrowserOpen = false;
          _pipOpen = false;
          _audioOpen = false;
          _volumeOpen = false;
          _audioClipSubpanel = null;
          _canvasDraft = null;
        });
        ref.read(selectedEditorToolProvider.notifier).state = EditorTool.text;
      });
    });

    ref.listen<String?>(selectedStickerLayerIdProvider(widget.projectId),
        (prev, next) {
      if (next == null || next == prev) return;
      _afterBuild(() {
        if (!mounted) return;
        if (_stickerOpen &&
            (_stickerTransformOpen ||
                _stickerAnimationOpen ||
                _stickerBrowserOpen)) {
          return;
        }
        setState(() {
          _stickerOpen = true;
          _stickerBrowserOpen = false;
          _stickerTransformOpen = false;
          _stickerAnimationOpen = false;
          _stickerReplaceMode = false;
          _textOpen = false;
          _pipOpen = false;
          _audioOpen = false;
          _volumeOpen = false;
          _audioClipSubpanel = null;
          _canvasDraft = null;
        });
        ref.read(selectedTextLayerIdProvider(widget.projectId).notifier).state =
            null;
        ref.read(selectedAudioTrackIdProvider(widget.projectId).notifier).state =
            null;
        ref.read(selectedEditorToolProvider.notifier).state = EditorTool.sticker;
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
          _videoOpacityOpen = false;
          _videoMaskOpen = false;
          _videoPrecutOpen = false;
          _voiceEffectOpen = false;
          _backgroundOpen = false;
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
      backgroundColor: kEditorStudioBackground,
      // The text composer is a bottom sheet that already pads itself above
      // the keyboard (see showEditorTextInputDialog) — letting the Scaffold
      // also resize would squeeze the whole canvas/preview upward.
      resizeToAvoidBottomInset: false,
      body: projectAsync.when(
        skipLoadingOnReload: true,
        skipLoadingOnRefresh: true,
        loading: () => const SafeArea(child: LoadingIndicator()),
        error: (error, _) {
          final failure = error is FailureException
              ? error.toFailure<EditorProject>()
              : Failure<EditorProject>(
                  message: error.toString(),
                  code: 'UNKNOWN',
                );
          return SafeArea(
            child: ErrorStateWidget<EditorProject>(
              failure: failure,
              onRetry: () =>
                  ref.invalidate(editorProjectProvider(widget.projectId)),
            ),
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
          final editHistory = ref.watch(editorHistoryProvider(project.id));
          final expandedAudioLanes = ref.watch(audioLanesExpandedProvider);
          final showTimelineAudio = audioMode ||
              project.audioTracks.isNotEmpty ||
              expandedAudioLanes;
          final selectedTextId =
              ref.watch(selectedTextLayerIdProvider(project.id));
          final selectedStickerId =
              ref.watch(selectedStickerLayerIdProvider(project.id));
          final selectedPipId =
              ref.watch(selectedPipLayerIdProvider(project.id));
          final overlayEditing = textMode ||
              stickerMode ||
              pipMode ||
              selectedTextId != null ||
              selectedStickerId != null ||
              selectedPipId != null;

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
            bottom: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final bottomInset = MediaQuery.paddingOf(context).bottom;
                final maxDockHeight = _dockMaxHeight(
                  context: context,
                  constraints: constraints,
                  textMode: textMode,
                  stickerMode: stickerMode,
                  audioMode: audioMode,
                  audioClipMode: audioClipMode,
                  pipMode: pipMode,
                  volumeMode: volumeMode,
                  extractMode: extractMode,
                  recordMode: recordMode,
                  filterMode: filterMode,
                  effectMode: effectMode,
                  aiMode: aiMode,
                  hasPipSelection: selectedPipId != null,
                );
                final fillDock = _dockFillsHeight(
                  stickerMode: stickerMode,
                  filterMode: filterMode,
                  effectMode: effectMode,
                  pipMode: pipMode,
                  hasPipSelection: selectedPipId != null,
                );
                return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!_immersivePreview)
                  EditorTopBar(
                    projectName: project.name,
                    canExport: clips.isNotEmpty,
                    canUndo: editHistory.canUndo,
                    canRedo: editHistory.canRedo,
                    onUndo: () => unawaited(_undoEdit()),
                    onRedo: () => unawaited(_redoEdit()),
                    immersivePreview: _immersivePreview,
                    onToggleImmersivePreview: _toggleImmersivePreview,
                    onBack: () => unawaited(_handleBack()),
                    onSave: () => unawaited(_saveDraftNow()),
                    onExport: () {
                      _flushPendingEdits();
                      showEditorExportSheet(
                        context: context,
                        ref: ref,
                        project: project,
                      );
                    },
                  ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: _immersivePreview
                          ? 0
                          : AdaptiveLayout.s(
                              context,
                              AdaptiveLayout.isTablet(context) ? 24 : 8,
                            ),
                    ),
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
                                  ? EditorEmptyPreview(onImport: _importVideos)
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
                            if (gestureMode) {
                              return GestureDetector(
                                onScaleStart: (_) =>
                                    _onPreviewScaleStart(canvas: canvasMode),
                                onScaleUpdate: (d) => _onPreviewScaleUpdate(
                                  d,
                                  canvas: canvasMode,
                                ),
                                child: frame,
                              );
                            }
                            if (clips.isNotEmpty &&
                                (_immersivePreview || !overlayEditing)) {
                              return GestureDetector(
                                behavior: HitTestBehavior.translucent,
                                onTap: _toggleImmersivePreview,
                                child: frame,
                              );
                            }
                            return frame;
                          },
                        ),
                        if (toolMode && clips.isNotEmpty && !overlayEditing)
                          const Positioned(
                            right: 8,
                            bottom: 8,
                            child: EditorPreviewPlayButton(compact: true),
                          ),
                      ],
                    ),
                  ),
                ),
                if (_immersivePreview)
                  ColoredBox(
                    color: kEditorStudioSurface.withValues(alpha: 0.86),
                    child: SafeArea(
                      top: false,
                      minimum: const EdgeInsets.only(bottom: 4),
                      child: EditorPlaybackBar(
                        immersivePreview: true,
                        onToggleImmersivePreview: _toggleImmersivePreview,
                      ),
                    ),
                  ),
                if (!_immersivePreview) ...[
                  const SizedBox(height: 4),
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      color: kEditorStudioSurface,
                      border: Border(
                        top: BorderSide(color: kEditorStudioDivider, width: 1),
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.only(bottom: bottomInset),
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth:
                                AdaptiveLayout.editorChromeMaxWidth(context),
                          ),
                          child: _wrapDockHeight(
                            fill: fillDock,
                            height: maxDockHeight,
                      child: ClipRect(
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
                          ? EditorDockColumn(
                              key: const ValueKey('audio-dock'),
                              // Volume needs more panel room; others favor timeline.
                              panelFlex: volumeMode ? 3 : 2,
                              timelineFlex: volumeMode ? 2 : 3,
                              panel: volumeMode
                                  ? EditorVolumePanel(
                                      originalMuted:
                                          project.originalAudioMuted,
                                      originalVolume:
                                          project.originalAudioVolume,
                                      originalDenoise:
                                          project.originalAudioDenoise,
                                      originalVoiceEnhance: project
                                          .originalAudioVoiceEnhance,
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
                                        return project
                                            .audioTracks.firstOrNull;
                                      }(),
                                      onConfirm: _clearToolDrafts,
                                      onBack: () => setState(
                                        () => _volumeOpen = false,
                                      ),
                                      onToggleOriginalMute: () {
                                        unawaited(
                                          ref
                                              .read(
                                                editorActionProvider
                                                    .notifier,
                                              )
                                              .updateOriginalAudio(
                                                projectId: widget.projectId,
                                                muted: !project
                                                    .originalAudioMuted,
                                              ),
                                        );
                                      },
                                      onOriginalVolumePreview: (v) {
                                        _previewOriginalVolume(v);
                                        _scheduleOriginalVolumeSave(v);
                                      },
                                      onOriginalVolumeCommit:
                                          _commitOriginalVolume,
                                      onMusicVolumePreview: (v) {
                                        final selectedId = ref.read(
                                          selectedAudioTrackIdProvider(
                                            project.id,
                                          ),
                                        );
                                        final track = project.audioTracks
                                                .where(
                                                  (t) => t.id == selectedId,
                                                )
                                                .firstOrNull ??
                                            project.audioTracks.firstOrNull;
                                        if (track == null) return;
                                        _previewTrackVolume(track.id, v);
                                        _scheduleTrackVolumeSave(
                                          track.id,
                                          v,
                                        );
                                      },
                                      onMusicVolumeCommit: (v) {
                                        final selectedId = ref.read(
                                          selectedAudioTrackIdProvider(
                                            project.id,
                                          ),
                                        );
                                        final track = project.audioTracks
                                                .where(
                                                  (t) => t.id == selectedId,
                                                )
                                                .firstOrNull ??
                                            project.audioTracks.firstOrNull;
                                        if (track == null) return;
                                        _commitTrackVolume(track.id, v);
                                      },
                                      onDenoise: (enabled) {
                                        unawaited(
                                          ref
                                              .read(
                                                editorActionProvider
                                                    .notifier,
                                              )
                                              .updateOriginalAudio(
                                                projectId: widget.projectId,
                                                denoise: enabled,
                                              ),
                                        );
                                      },
                                      onVoiceEnhance: (enabled) {
                                        unawaited(
                                          ref
                                              .read(
                                                editorActionProvider
                                                    .notifier,
                                              )
                                              .updateOriginalAudio(
                                                projectId: widget.projectId,
                                                voiceEnhance: enabled,
                                              ),
                                        );
                                      },
                                      onAutoDuck: (enabled) {
                                        unawaited(
                                          ref
                                              .read(
                                                editorActionProvider
                                                    .notifier,
                                              )
                                              .updateOriginalAudio(
                                                projectId: widget.projectId,
                                                autoDuckMusic: enabled,
                                              ),
                                        );
                                      },
                                    )
                                  : extractMode
                                      ? EditorExtractAudioPanel(
                                          clips: clips,
                                          selectedClipId: clips.isEmpty
                                              ? null
                                              : clips[safeIndex].id,
                                          onSelectClip: (id) {
                                            final index = clips
                                                .indexWhere((c) => c.id == id);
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
                                            unawaited(
                                              _extractSelectedClip(project),
                                            );
                                          },
                                          onConfirm: () => setState(
                                            () => _extractOpen = false,
                                          ),
                                          onBack: () => setState(
                                            () => _extractOpen = false,
                                          ),
                                        )
                                      : recordMode
                                          ? EditorAudioRecordPanel(
                                              onConfirm: () {
                                                _clearLiveVoiceRecording();
                                                ref
                                                    .read(
                                                      editorPlaybackProvider
                                                          .notifier,
                                                    )
                                                    .forceClearScrub();
                                                setState(
                                                  () => _recordOpen = false,
                                                );
                                              },
                                              onBack: () {
                                                _clearLiveVoiceRecording();
                                                ref
                                                    .read(
                                                      editorPlaybackProvider
                                                          .notifier,
                                                    )
                                                    .forceClearScrub();
                                                setState(
                                                  () => _recordOpen = false,
                                                );
                                              },
                                              onStarted: () =>
                                                  _onRecordStarted(project),
                                              onStopped: _onRecordStopped,
                                              onDiscard:
                                                  _clearLiveVoiceRecording,
                                              onElapsed: (elapsed) =>
                                                  _onRecordTick(
                                                project,
                                                elapsed,
                                              ),
                                              onSave:
                                                  (path, durationMs) async {
                                                final ok = await ref
                                                    .read(
                                                      editorActionProvider
                                                          .notifier,
                                                    )
                                                    .addRecordedAudio(
                                                      projectId:
                                                          widget.projectId,
                                                      recordedPath: path,
                                                      timelineStartMs:
                                                          _recordOriginTimelineMs,
                                                      fallbackDurationMs:
                                                          durationMs,
                                                    );
                                                if (ok && mounted) {
                                                  _clearLiveVoiceRecording();
                                                  ref
                                                      .read(
                                                        audioLanesExpandedProvider
                                                            .notifier,
                                                      )
                                                      .state = true;
                                                  setState(() {
                                                    _recordOpen = false;
                                                    _audioOpen = true;
                                                  });
                                                }
                                                return ok;
                                              },
                                            )
                                          : EditorAudioPanel(
                                              onConfirm: _clearToolDrafts,
                                              onAction: (action) =>
                                                  _onAudioAction(action),
                                              selected: _audioSelected,
                                              busy:
                                                  isImporting || _extracting,
                                            ),
                              timeline: EditorTimelineDock(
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
                                showAudioLanes: showTimelineAudio,
                                textTrimMode: false,
                              ),
                            )
                          : stickerMode
                              ? KeyedSubtree(
                                  key: const ValueKey('sticker-dock'),
                                  child: _stickerAnimationOpen
                                      ? _stickerAnimationDock(
                                          project: project,
                                        )
                                      : _stickerTransformOpen
                                          ? Builder(
                                              builder: (context) {
                                                final selectedStickerId =
                                                    ref.watch(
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
                                                      _updateStickerTransform(
                                                    x: v,
                                                  ),
                                                  onY: (v) =>
                                                      _updateStickerTransform(
                                                    y: v,
                                                  ),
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
                                                  trackClipOptions: [
                                                    for (var i = 0;
                                                        i <
                                                            project.videoClips
                                                                .length;
                                                        i++)
                                                      (
                                                        id: project
                                                            .videoClips[i].id,
                                                        label: 'Clip ${i + 1}',
                                                      ),
                                                  ],
                                                  onTrackClip: (clipId) {
                                                    unawaited(
                                                      ref
                                                          .read(
                                                            editorActionProvider
                                                                .notifier,
                                                          )
                                                          .setStickerLayerMotionTrack(
                                                            projectId: widget
                                                                .projectId,
                                                            layerId:
                                                                selectedLayer
                                                                    .id,
                                                            trackClipId:
                                                                clipId,
                                                          ),
                                                    );
                                                  },
                                                  poseTrackBusy:
                                                      _poseTrackBusy,
                                                  onPoseTrackTarget: (target) {
                                                    unawaited(
                                                      _applyStickerPoseTrack(
                                                        layerId:
                                                            selectedLayer.id,
                                                        target: target,
                                                      ),
                                                    );
                                                  },
                                                );
                                              },
                                            )
                                          : _stickerBrowserOpen
                                              ? EditorStickerPanel(
                                                  key: ValueKey(
                                                    'sticker-browser-$_stickerSelected'
                                                    '${_stickerReplaceMode ? '-replace' : ''}',
                                                  ),
                                                  onConfirm: () {
                                                    setState(() {
                                                      _stickerBrowserOpen =
                                                          false;
                                                      _stickerReplaceMode =
                                                          false;
                                                    });
                                                  },
                                                  onStickerSelected:
                                                      _onStickerPicked,
                                                  initialCategory:
                                                      _stickerSelected ==
                                                              EditorStickerAction
                                                                  .emoji
                                                          ? sticker_model
                                                              .StickerCategory
                                                              .emoji
                                                          : _stickerSelected ==
                                                                  EditorStickerAction
                                                                      .gif
                                                              ? sticker_model
                                                                  .StickerCategory
                                                                  .gif
                                                              : sticker_model
                                                                  .StickerCategory
                                                                  .trending,
                                                )
                                              : EditorDockColumn(
                                                  panel: Builder(
                                                    builder: (context) {
                                                      final selectedStickerId =
                                                          ref.watch(
                                                        selectedStickerLayerIdProvider(
                                                          project.id,
                                                        ),
                                                      );
                                                      final liveSticker =
                                                          ref.watch(
                                                        liveStickerTimelineLayerProvider,
                                                      );
                                                      final selectedLayer =
                                                          (liveSticker !=
                                                                      null &&
                                                                  liveSticker
                                                                          .id ==
                                                                      selectedStickerId)
                                                              ? liveSticker
                                                              : _stickerLayerById(
                                                                  project,
                                                                  selectedStickerId,
                                                                );
                                                      return EditorStickerControls(
                                                        onConfirm:
                                                            _clearToolDrafts,
                                                        onAction: (action) =>
                                                            _onStickerAction(
                                                          action,
                                                          project,
                                                        ),
                                                        selected:
                                                            _stickerSelected,
                                                        timelineTrimMode:
                                                            _stickerTimelineTrimMode,
                                                        compact: true,
                                                        selectedStickerLayerId:
                                                            selectedStickerId,
                                                        selectedLayer:
                                                            selectedLayer,
                                                        onEditSticker:
                                                            selectedStickerId !=
                                                                    null
                                                                ? _editSelectedStickerLayer
                                                                : null,
                                                        onDeleteSticker:
                                                            selectedStickerId !=
                                                                    null
                                                                ? _deleteSelectedStickerLayer
                                                                : null,
                                                        onDuplicateSticker:
                                                            selectedStickerId !=
                                                                    null
                                                                ? _duplicateSelectedStickerLayer
                                                                : null,
                                                      );
                                                    },
                                                  ),
                                                  timeline: EditorTimelineDock(
                                                    projectId: project.id,
                                                    clips: clips,
                                                    audioTracks:
                                                        project.audioTracks,
                                                    textLayers:
                                                        project.textLayers,
                                                    stickerLayers:
                                                        project.stickerLayers,
                                                    isAdding: isImporting,
                                                    onAddMedia: _importVideos,
                                                    onSelectOriginalAudio:
                                                        _onSelectOriginalAudio,
                                                    onVideoClipTap:
                                                        _onVideoClipTap,
                                                    showAudioLanes:
                                                        showTimelineAudio,
                                                    textTrimMode: false,
                                                    stickerTrimMode:
                                                        _stickerTimelineTrimMode,
                                                  ),
                                                ),
                                )
                          : pipMode
                              ? Builder(
                                  key: const ValueKey('pip-dock'),
                                  builder: (context) {
                                    final selectedPipLayer = () {
                                      final id = ref.watch(
                                        selectedPipLayerIdProvider(
                                          project.id,
                                        ),
                                      );
                                      if (id == null) return null;
                                      for (final layer in project.pipLayers) {
                                        if (layer.id == id) return layer;
                                      }
                                      return null;
                                    }();
                                    return EditorDockColumn(
                                      expandPanel: selectedPipLayer != null,
                                      panelFlex: selectedPipLayer != null ? 3 : 2,
                                      timelineFlex:
                                          selectedPipLayer != null ? 2 : 3,
                                      panel: EditorPipPanel(
                                        isAdding: isImporting,
                                        selectedLayer: selectedPipLayer,
                                        onConfirm: _clearToolDrafts,
                                        onAddPipVideo: () async {
                                          final playback = ref
                                              .read(editorPlaybackProvider);
                                          final timelineMs = playback.isReady
                                              ? playback
                                                  .position.inMilliseconds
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
                                          final playback = ref
                                              .read(editorPlaybackProvider);
                                          final timelineMs = playback.isReady
                                              ? playback
                                                  .position.inMilliseconds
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
                                                  editorActionProvider
                                                      .notifier,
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
                                          final messenger =
                                              ScaffoldMessenger.of(context);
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
                                            messenger.showSnackBar(
                                              const SnackBar(
                                                content: Text('PIP deleted'),
                                              ),
                                            );
                                          } else {
                                            messenger.showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Could not delete PIP',
                                                ),
                                              ),
                                            );
                                          }
                                        },
                                      ),
                                      timeline: EditorTimelineDock(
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
                                        showAudioLanes: showTimelineAudio,
                                        textTrimMode: false,
                                      ),
                                    );
                                  },
                                )
                          : textMode
                              ? Column(
                                  key: const ValueKey('text-dock'),
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    if (_textStyleOpen)
                                      _textStyleDock(project: project)
                                    else if (_textTransformOpen)
                                      _textTransformDock(project: project)
                                    else if (_textAnimationOpen)
                                      Expanded(
                                        child: _textAnimationDock(
                                          project: project,
                                        ),
                                      )
                                    else if (_introOutroOpen)
                                      EditorIntroOutroPanel(
                                        onConfirm: () {
                                          setState(() => _introOutroOpen = false);
                                        },
                                        onBack: () {
                                          setState(() => _introOutroOpen = false);
                                        },
                                        onApply: (pack) async {
                                          final ok = await ref
                                              .read(editorActionProvider.notifier)
                                              .applyIntroOutroPack(
                                                projectId: widget.projectId,
                                                pack: pack,
                                              );
                                          if (!mounted) return;
                                          ScaffoldMessenger.of(context)
                                            ..hideCurrentSnackBar()
                                            ..showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  ok
                                                      ? '${pack.label} added'
                                                      : 'Could not apply pack',
                                                ),
                                              ),
                                            );
                                        },
                                      )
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
                                        isCaptionSelected: project.textLayers
                                            .any(
                                              (l) =>
                                                  l.isCaption &&
                                                  l.id ==
                                                      ref.watch(
                                                        selectedTextLayerIdProvider(
                                                          project.id,
                                                        ),
                                                      ),
                                            ),
                                        captionCount: project.textLayers
                                            .where((l) => l.isCaption)
                                            .length,
                                        onClearCaptions: () =>
                                            unawaited(_onClearCaptions()),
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
                                    if (!textSubPanelOpen)
                                      Flexible(
                                        fit: FlexFit.loose,
                                        child: EditorTimelineDock(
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
                                        showAudioLanes: showTimelineAudio,
                                        textTrimMode: _textTimelineTrimMode,
                                      ),
                                      ),
                                  ],
                                )
                          : filterMode
                              ? SizedBox.expand(
                                  child: EditorFilterPanel(
                                  key: ValueKey(
                                    'filter-panel-${clips.isEmpty ? 'none' : clips[safeIndex].id}',
                                  ),
                                  state: ref.watch(draftClipFilterProvider) ??
                                      (clips.isEmpty
                                          ? const ClipFilterState()
                                          : clips[safeIndex].filter),
                                  autoColorGradeBusy: _autoColorGradeBusy,
                                  onAutoColorGrade: (presetId) {
                                    if (clips.isEmpty) return;
                                    final targetId = clips[safeIndex].id;
                                    final preset = switch (presetId) {
                                      'cinematic' =>
                                        AutoColorGradePreset.cinematic,
                                      'vibrant' => AutoColorGradePreset.vibrant,
                                      'soft' => AutoColorGradePreset.soft,
                                      'cool' => AutoColorGradePreset.cool,
                                      'warm' => AutoColorGradePreset.warm,
                                      _ => AutoColorGradePreset.auto,
                                    };
                                    setState(() => _autoColorGradeBusy = true);
                                    unawaited(() async {
                                      final grade = await ref
                                          .read(
                                            editorActionProvider.notifier,
                                          )
                                          .autoColorGradeClip(
                                            projectId: widget.projectId,
                                            clipId: targetId,
                                            preset: preset,
                                          );
                                      if (!mounted) return;
                                      setState(
                                        () => _autoColorGradeBusy = false,
                                      );
                                      if (grade != null) {
                                        ref
                                            .read(
                                              draftClipFilterProvider.notifier,
                                            )
                                            .state = grade;
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              '${preset.label} grade applied',
                                            ),
                                          ),
                                        );
                                      }
                                    }());
                                  },
                                  matchColorSources: [
                                    for (var i = 0; i < clips.length; i++)
                                      if (i != safeIndex)
                                        (
                                          id: clips[i].id,
                                          label: 'Clip ${i + 1}'
                                              '${clips[i].originalFileName != null ? ' · ${clips[i].originalFileName}' : ''}',
                                        ),
                                  ],
                                  onMatchColor: (sourceId) {
                                    if (clips.isEmpty) return;
                                    final targetId = clips[safeIndex].id;
                                    unawaited(() async {
                                      final ok = await ref
                                          .read(
                                            editorActionProvider.notifier,
                                          )
                                          .matchClipColor(
                                            projectId: widget.projectId,
                                            targetClipId: targetId,
                                            sourceClipId: sourceId,
                                          );
                                      if (!mounted) return;
                                      if (ok) {
                                        final project = ref
                                            .read(
                                              editorProjectProvider(
                                                widget.projectId,
                                              ),
                                            )
                                            .valueOrNull;
                                        final matched = project?.videoClips
                                            .where((c) => c.id == targetId)
                                            .firstOrNull
                                            ?.filter;
                                        if (matched != null) {
                                          ref
                                              .read(
                                                draftClipFilterProvider
                                                    .notifier,
                                              )
                                              .state = matched;
                                        }
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text('Color matched'),
                                          ),
                                        );
                                      }
                                    }());
                                  },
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
                                ),
                                )
                          : effectMode
                              ? SizedBox.expand(
                                  child: EditorEffectsPanel(
                                  key: const ValueKey('effect-panel'),
                                  committedId: project.look.visualEffect,
                                  committedIntensity:
                                      project.look.visualEffectIntensity,
                                  onPreview: (id) {
                                    ref
                                        .read(
                                          pendingVisualEffectProvider.notifier,
                                        )
                                        .state = id;
                                  },
                                  onIntensityPreview: (intensity) {
                                    unawaited(
                                      ref
                                          .read(editorActionProvider.notifier)
                                          .updatePreviewLook(
                                            projectId: widget.projectId,
                                            look: project.look.copyWith(
                                              visualEffectIntensity: intensity,
                                            ),
                                          ),
                                    );
                                  },
                                  onCancel: _clearToolDrafts,
                                  onConfirm: (id, intensity) {
                                    unawaited(
                                      ref
                                          .read(editorActionProvider.notifier)
                                          .updatePreviewLook(
                                            projectId: widget.projectId,
                                            look: project.look.copyWith(
                                              visualEffect:
                                                  id == 'none' ? null : id,
                                              visualEffectIntensity: intensity,
                                              clearEffect: id == 'none',
                                            ),
                                          ),
                                    );
                                    _clearToolDrafts();
                                  },
                                ),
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
                                    smoothSlowMo,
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
                                            smoothSlowMo: smoothSlowMo,
                                          ),
                                    );
                                  },
                                )
                          : opacityMode && clips.isNotEmpty
                              ? EditorVideoClipOpacityPanel(
                                  key: const ValueKey('video-opacity-panel'),
                                  opacity: clips[safeIndex].opacity,
                                  onConfirm: _clearToolDrafts,
                                  onBack: _clearToolDrafts,
                                  onChanged: (value) {
                                    unawaited(
                                      ref
                                          .read(editorActionProvider.notifier)
                                          .updateClipOpacity(
                                            projectId: widget.projectId,
                                            clipId: clips[safeIndex].id,
                                            opacity: value,
                                          ),
                                    );
                                  },
                                )
                          : maskMode && clips.isNotEmpty
                              ? EditorVideoClipMaskPanel(
                                  key: const ValueKey('video-mask-panel'),
                                  shape: clips[safeIndex].mask,
                                  onConfirm: _clearToolDrafts,
                                  onBack: _clearToolDrafts,
                                  onChanged: (shape) {
                                    unawaited(
                                      ref
                                          .read(editorActionProvider.notifier)
                                          .updateClipMaskShape(
                                            projectId: widget.projectId,
                                            clipId: clips[safeIndex].id,
                                            maskShape: shape.name,
                                          ),
                                    );
                                  },
                                )
                          : precutMode && clips.isNotEmpty
                              ? EditorPrecutPanel(
                                  key: ValueKey(
                                    'video-precut-${clips[safeIndex].id}',
                                  ),
                                  clip: clips[safeIndex],
                                  onConfirm: _clearToolDrafts,
                                  onBack: _clearToolDrafts,
                                  onApplyTrim: (startMs, endMs) async {
                                    final ok = await ref
                                        .read(editorActionProvider.notifier)
                                        .applyTrim(
                                          projectId: widget.projectId,
                                          clipId: clips[safeIndex].id,
                                          trimStartMs: startMs,
                                          trimEndMs: endMs,
                                        );
                                    if (mounted && !ok) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                          content: Text('Could not trim clip'),
                                        ),
                                      );
                                    }
                                    return ok;
                                  },
                                  onApplyCut: (cutStart, cutEnd) async {
                                    final ok = await ref
                                        .read(editorActionProvider.notifier)
                                        .cutOutVideoClipRange(
                                          projectId: widget.projectId,
                                          clipId: clips[safeIndex].id,
                                          cutStartSourceMs: cutStart,
                                          cutEndSourceMs: cutEnd,
                                        );
                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            ok
                                                ? 'Middle section removed'
                                                : 'Cut needs enough left & right',
                                          ),
                                        ),
                                      );
                                    }
                                    return ok;
                                  },
                                  onSplit: () async {
                                    final ok = await ref
                                        .read(editorActionProvider.notifier)
                                        .splitVideoClip(
                                          projectId: widget.projectId,
                                          clipId: clips[safeIndex].id,
                                          playheadTimelineMs:
                                              _playheadTimelineMs(project),
                                        );
                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            ok
                                                ? 'Split at playhead'
                                                : 'Move playhead over the clip',
                                          ),
                                        ),
                                      );
                                    }
                                    return ok;
                                  },
                                  onStepFrame: (deltaMs) {
                                    final next =
                                        _playheadTimelineMs(project) + deltaMs;
                                    unawaited(
                                      ref
                                          .read(editorPlaybackProvider.notifier)
                                          .seekPlayheadToTimelineMs(
                                            clips: clips,
                                            timelineMs: next.clamp(
                                              0,
                                              project.timelineDurationMs,
                                            ),
                                          ),
                                    );
                                  },
                                )
                          : voiceEffectMode
                              ? EditorVoiceEffectPanel(
                                  key: const ValueKey('voice-effect-panel'),
                                  selectedId: project.originalAudioVoiceEffect,
                                  applyToAll: _voiceEffectApplyAll,
                                  onApplyToAllChanged: (v) =>
                                      setState(() => _voiceEffectApplyAll = v),
                                  onConfirm: _clearToolDrafts,
                                  onBack: _clearToolDrafts,
                                  onPresetSelected: (preset) {
                                    unawaited(
                                      ref
                                          .read(editorActionProvider.notifier)
                                          .applyVoiceEffect(
                                            projectId: widget.projectId,
                                            voiceEffect: preset.id,
                                            pitchSemitones:
                                                preset.pitchSemitones,
                                            applyToAllClips:
                                                _voiceEffectApplyAll,
                                          ),
                                    );
                                  },
                                )
                          : backgroundMode
                              ? EditorBackgroundPanel(
                                  key: const ValueKey('background-panel'),
                                  canvas: _canvasDraft ?? project.canvas,
                                  onConfirm: () {
                                    final draft = _canvasDraft;
                                    if (draft != null) {
                                      unawaited(
                                        ref
                                            .read(editorActionProvider.notifier)
                                            .updateCanvas(
                                              projectId: widget.projectId,
                                              canvas: draft,
                                            ),
                                      );
                                    }
                                    _clearToolDrafts();
                                  },
                                  onBack: _clearToolDrafts,
                                  onChanged: (next) {
                                    setState(() => _canvasDraft = next);
                                    unawaited(
                                      ref
                                          .read(editorActionProvider.notifier)
                                          .updateCanvas(
                                            projectId: widget.projectId,
                                            canvas: next,
                                          ),
                                    );
                                  },
                                )
                          : aiMode
                              ? EditorAiPanel(
                                  key: const ValueKey('ai-panel'),
                                  languageCode: _aiLanguage,
                                  onLanguageChanged: (code) =>
                                      setState(() => _aiLanguage = code),
                                  captionStyle: _captionStyle,
                                  onCaptionStyleChanged: (style) => unawaited(
                                    _onCaptionStyleChanged(style),
                                  ),
                                  onClearCaptions: () =>
                                      unawaited(_onClearCaptions()),
                                  captionCount: project.textLayers
                                      .where((layer) => layer.isCaption)
                                      .length,
                                  busyAction: _aiBusy,
                                  progress: _aiProgress,
                                  statusMessage: _aiStatus,
                                  errorMessage: _aiError,
                                  canAiCut: clips.isNotEmpty,
                                  canAutoCaption: ref
                                      .read(speechToTextRepositoryProvider)
                                      .isConfigured,
                                  canLlm: AiEnv.isLlmConfigured,
                                  canTts: AiEnv.isTtsConfigured,
                                  silenceDepth: _aiSilenceDepth,
                                  onSilenceDepthChanged: (v) =>
                                      setState(() => _aiSilenceDepth = v),
                                  onViralTemplate: (_) {},
                                  onConfirm: _clearToolDrafts,
                                  onCancel: _cancelActiveAiJob,
                                  onAction: (action) => unawaited(
                                    _onAiAction(action, project),
                                  ),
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
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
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
                                    Flexible(
                                      fit: FlexFit.loose,
                                      child: EditorTimelineDock(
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
                                        showAudioLanes: showTimelineAudio,
                                        textTrimMode: _textTimelineTrimMode,
                                      ),
                                    ),
                                  ],
                                ),
                ),
                  ),
                    ),
                      ),
                    ),
                  ),
                  ),
                ],
              ],
            );
              },
            ),
          ),
          );
        },
      ),
    );
  }
}

/// Owns its [TextEditingController] so dispose happens with the route, not
/// while the dialog exit animation still holds the [TextField].
class _AskAiPromptDialog extends StatefulWidget {
  const _AskAiPromptDialog();

  @override
  State<_AskAiPromptDialog> createState() => _AskAiPromptDialogState();
}

class _AskAiPromptDialogState extends State<_AskAiPromptDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Ask AI'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Describe what you want. We’ll suggest a tool — nothing runs until you confirm.',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              hintText: 'e.g. add captions, cut silence, beat sync…',
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Suggest'),
        ),
      ],
    );
  }
}
