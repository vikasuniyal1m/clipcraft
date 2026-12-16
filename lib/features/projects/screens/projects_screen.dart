// Projects tab — InShot-style editor home with create actions.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/api/api_result.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/utils/adaptive_layout.dart';
import '../../../core/widgets/custom_dialog.dart';
import '../../../core/widgets/error_state_widget.dart';
import '../../../core/widgets/loading_indicator.dart';
import '../../collage/models/collage_mode.dart';
import '../../collage/providers/ai_blend_provider.dart';
import '../../collage/providers/collage_provider.dart';
import '../../collage/providers/freestyle_provider.dart';
import '../../collage/providers/stitch_provider.dart';
import '../../collage/data/ai_blend_draft_repository.dart';
import '../../collage/data/collage_draft_repository.dart';
import '../../collage/data/freestyle_draft_repository.dart';
import '../../collage/widgets/collage_entry_sheet.dart';
import '../../photo/data/photo_draft_repository.dart';
import '../../photo/providers/photo_editor_provider.dart';
import '../models/editor_project.dart';
import '../providers/project_action_provider.dart';
import '../providers/projects_provider.dart';
import '../widgets/create_new_section.dart';
import '../widgets/editor_home_background.dart';
import '../widgets/editor_home_header.dart';
import '../widgets/rename_draft_dialog.dart';
import '../widgets/video_entry_sheet.dart';
import '../widgets/recent_projects_section.dart';
import '../providers/pending_sticker_provider.dart';
import '../widgets/whats_new_section.dart';

/// Editor landing screen (first tab after login).
class ProjectsScreen extends ConsumerStatefulWidget {
  /// Creates the projects home screen.
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(analyticsServiceProvider).logScreenView('projects');
    });
  }

  Future<void> _openVideoEntry() async {
    final project = await showVideoEntrySheet(context: context, ref: ref);
    if (!mounted || project == null) return;
    context.push(AppRoutes.editorPath(project.id));
  }

  Future<void> _openPhotoEntry() async {
    final drafts = await ref.read(photoDraftRepositoryProvider).listDrafts();
    if (!mounted) return;

    if (drafts.isNotEmpty) {
      final choice = await _showPhotoEntrySheet(drafts);
      if (!mounted || choice == null) return;
      if (choice == _newPhotoChoice) {
        await _pickNewPhoto();
      } else {
        await _resumePhotoDraft(choice);
      }
      return;
    }
    await _pickNewPhoto();
  }

  static const _newPhotoChoice = '__new__';

  Future<void> _pickNewPhoto() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (!mounted || picked == null) return;
    ref.read(activePhotoDraftIdProvider.notifier).state = null;
    ref.read(photoEditorProvider.notifier).start(picked.path);
    if (!mounted) return;
    await context.push(AppRoutes.photoEditor);
  }

  Future<void> _resumePhotoDraft(String draftId) async {
    final project = await ref
        .read(photoDraftRepositoryProvider)
        .loadDraft(draftId);
    if (!mounted || project == null) return;
    ref.read(activePhotoDraftIdProvider.notifier).state = draftId;
    ref.read(photoEditorProvider.notifier).resume(project);
    if (!mounted) return;
    await context.push(AppRoutes.photoEditor);
  }

  /// Returns [_newPhotoChoice], a draft id, or null (dismissed).
  Future<String?> _showPhotoEntrySheet(List<PhotoDraftSummary> drafts) {
    final home = context.editorHomeTheme;
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: home.createCardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Photo',
                  style: TextStyle(
                    color: home.brandTextColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.add_photo_alternate_rounded,
                    color: home.linkTextColor,
                  ),
                  title: Text(
                    'New Photo',
                    style: TextStyle(color: home.brandTextColor),
                  ),
                  onTap: () => Navigator.of(context).pop(_newPhotoChoice),
                ),
                const SizedBox(height: 8),
                Text(
                  'Resume a draft',
                  style: TextStyle(color: home.actionLabelColor, fontSize: 12),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 96,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: drafts.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final draft = drafts[index];
                      return GestureDetector(
                        onTap: () => Navigator.of(context).pop(draft.id),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(draft.thumbnailPath),
                            width: 80,
                            height: 96,
                            fit: BoxFit.cover,
                            cacheWidth: 160,
                            filterQuality: FilterQuality.low,
                            gaplessPlayback: true,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openCollageEntry() async {
    final mode = await showCollageEntrySheet(context: context);
    if (!mounted || mode == null) return;
    if (mode == CollageMode.grid) {
      // Grid mode normally picks photos + layout + border FIRST
      // (InShot-style, CollageGalleryScreen) — the real editor only opens
      // once that's confirmed, instead of starting empty with the first
      // layout. But if there's a saved draft, offer to resume it first
      // (same "New / resume a draft" entry pattern as Freestyle/AI Blend),
      // otherwise saved grid collages were never reachable again.
      final drafts = await ref.read(collageDraftRepositoryProvider).listDrafts();
      if (!mounted) return;
      if (drafts.isNotEmpty) {
        final choice = await _showCollageEntrySheet(drafts);
        if (!mounted || choice == null) return;
        if (choice == _newPhotoChoice) {
          await context.push(AppRoutes.collageGallery);
          return;
        }
        final project = await ref
            .read(collageDraftRepositoryProvider)
            .loadDraft(choice);
        if (!mounted || project == null) return;
        ref.read(activeCollageDraftIdProvider.notifier).state = choice;
        ref.read(collageProvider.notifier).resume(project);
        await context.push(AppRoutes.collageEditor, extra: mode);
        return;
      }
      await context.push(AppRoutes.collageGallery);
      return;
    }
    switch (mode) {
      case CollageMode.grid:
        break; // handled above
      case CollageMode.freestyle:
        final drafts = await ref
            .read(freestyleDraftRepositoryProvider)
            .listDrafts();
        if (!mounted) return;
        if (drafts.isNotEmpty) {
          final choice = await _showFreestyleEntrySheet(drafts);
          if (!mounted || choice == null) return;
          if (choice == _newPhotoChoice) {
            ref.read(freestyleProvider.notifier).start();
          } else {
            final project = await ref
                .read(freestyleDraftRepositoryProvider)
                .loadDraft(choice);
            if (!mounted || project == null) return;
            ref.read(activeFreestyleDraftIdProvider.notifier).state = choice;
            ref.read(freestyleProvider.notifier).resume(project);
          }
        } else {
          ref.read(freestyleProvider.notifier).start();
        }
      case CollageMode.stitch:
        ref.read(stitchProvider.notifier).start();
      case CollageMode.aiBlend:
        // AI Blend reuses the same canvas/gesture ENGINE as Freestyle
        // (FreestyleProject/freestyleProvider) but is a distinct workflow:
        // Background + Overlay(s), not N equal floating photos — so a new
        // session starts by picking ONE base photo first (see
        // startWithBackground), not a multi-pick.
        final drafts = await ref
            .read(aiBlendDraftRepositoryProvider)
            .listDrafts();
        if (!mounted) return;
        if (drafts.isNotEmpty) {
          final choice = await _showAiBlendEntrySheet(drafts);
          if (!mounted || choice == null) return;
          if (choice == _newPhotoChoice) {
            if (!await _startAiBlendWithBackgroundPick()) return;
          } else {
            final project = await ref
                .read(aiBlendDraftRepositoryProvider)
                .loadDraft(choice);
            if (!mounted || project == null) return;
            ref.read(activeAiBlendDraftIdProvider.notifier).state = choice;
            ref.read(freestyleProvider.notifier).resume(project);
          }
        } else {
          if (!await _startAiBlendWithBackgroundPick()) return;
        }
    }
    if (!mounted) return;
    await context.push(AppRoutes.collageEditor, extra: mode);
  }

  /// Picks the ONE base photo a new AI Blend session starts from — see
  /// [FreestyleProject.backgroundImagePath]. Returns false (picks nothing,
  /// starts nothing) if the user backs out of the picker.
  Future<bool> _startAiBlendWithBackgroundPick() async {
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (!mounted || picked == null) return false;
    ref.read(freestyleProvider.notifier).startWithBackground(picked.path);
    return true;
  }

  /// Same "New / resume a draft" sheet shape as [_showPhotoEntrySheet],
  /// just for grid-collage drafts.
  Future<String?> _showCollageEntrySheet(List<CollageDraftSummary> drafts) {
    final home = context.editorHomeTheme;
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: home.createCardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Collage',
                  style: TextStyle(
                    color: home.brandTextColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.add_photo_alternate_rounded,
                    color: home.linkTextColor,
                  ),
                  title: Text(
                    'New Collage',
                    style: TextStyle(color: home.brandTextColor),
                  ),
                  onTap: () => Navigator.of(context).pop(_newPhotoChoice),
                ),
                const SizedBox(height: 8),
                Text(
                  'Resume a draft',
                  style: TextStyle(color: home.actionLabelColor, fontSize: 12),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 96,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: drafts.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final draft = drafts[index];
                      return GestureDetector(
                        onTap: () => Navigator.of(context).pop(draft.id),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(draft.thumbnailPath),
                            width: 80,
                            height: 96,
                            fit: BoxFit.cover,
                            cacheWidth: 160,
                            filterQuality: FilterQuality.low,
                            gaplessPlayback: true,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Same "New / resume a draft" sheet shape as [_showPhotoEntrySheet],
  /// just for AI Blend drafts.
  Future<String?> _showAiBlendEntrySheet(List<FreestyleDraftSummary> drafts) {
    final home = context.editorHomeTheme;
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: home.createCardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'AI Blend',
                  style: TextStyle(
                    color: home.brandTextColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.add_photo_alternate_rounded,
                    color: home.linkTextColor,
                  ),
                  title: Text(
                    'New AI Blend',
                    style: TextStyle(color: home.brandTextColor),
                  ),
                  onTap: () => Navigator.of(context).pop(_newPhotoChoice),
                ),
                const SizedBox(height: 8),
                Text(
                  'Resume a draft',
                  style: TextStyle(color: home.actionLabelColor, fontSize: 12),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 96,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: drafts.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final draft = drafts[index];
                      return GestureDetector(
                        onTap: () => Navigator.of(context).pop(draft.id),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(draft.thumbnailPath),
                            width: 80,
                            height: 96,
                            fit: BoxFit.cover,
                            cacheWidth: 160,
                            filterQuality: FilterQuality.low,
                            gaplessPlayback: true,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Same "New / resume a draft" sheet shape as [_showPhotoEntrySheet],
  /// just for Freestyle collage drafts.
  Future<String?> _showFreestyleEntrySheet(List<FreestyleDraftSummary> drafts) {
    final home = context.editorHomeTheme;
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: home.createCardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Freestyle',
                  style: TextStyle(
                    color: home.brandTextColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.add_photo_alternate_rounded,
                    color: home.linkTextColor,
                  ),
                  title: Text(
                    'New Freestyle',
                    style: TextStyle(color: home.brandTextColor),
                  ),
                  onTap: () => Navigator.of(context).pop(_newPhotoChoice),
                ),
                const SizedBox(height: 8),
                Text(
                  'Resume a draft',
                  style: TextStyle(color: home.actionLabelColor, fontSize: 12),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 96,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: drafts.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final draft = drafts[index];
                      return GestureDetector(
                        onTap: () => Navigator.of(context).pop(draft.id),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(draft.thumbnailPath),
                            width: 80,
                            height: 96,
                            fit: BoxFit.cover,
                            cacheWidth: 160,
                            filterQuality: FilterQuality.low,
                            gaplessPlayback: true,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmDelete(EditorProject project) async {
    final confirmed = await showCustomDialog(
      context: context,
      title: 'Delete draft?',
      message: '"${project.name}" will be removed from this device.',
      confirmLabel: 'Delete',
      cancelLabel: 'Cancel',
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    await ref.read(projectActionProvider.notifier).deleteProject(project.id);
  }

  Future<void> _renameProject(EditorProject project) async {
    final newName = await showRenameDraftDialog(
      context: context,
      initialName: project.name,
    );
    if (newName == null || newName.isEmpty || !mounted) return;
    await ref
        .read(projectActionProvider.notifier)
        .renameProject(id: project.id, name: newName);
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final projectsAsync = ref.watch(projectsListProvider);
    final action = ref.watch(projectActionProvider);
    final isBusy = action.isLoading;

    return Scaffold(
      backgroundColor: home.pageBackgroundGradientEnd,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: EditorHomeBackground()),
          SafeArea(
            child: projectsAsync.when(
              loading: () => const LoadingIndicator(),
              error: (error, _) {
                final failure = error is FailureException
                    ? error.toFailure<List<EditorProject>>()
                    : Failure<List<EditorProject>>(
                        message: error.toString(),
                        code: 'UNKNOWN',
                      );
                return ErrorStateWidget<List<EditorProject>>(
                  failure: failure,
                  onRetry: () => ref.invalidate(projectsListProvider),
                );
              },
              data: (projects) {
                final hPad = AdaptiveLayout.horizontalPadding(context);
                final maxW = AdaptiveLayout.pageMaxWidth(context);
                return CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: hPad),
                      sliver: SliverToBoxAdapter(
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: maxW),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                SizedBox(
                                  height: AdaptiveLayout.s(
                                    context,
                                    home.homeContentTopSpacing,
                                  ),
                                ),
                                const EditorHomeHeader(),
                                SizedBox(
                                  height: AdaptiveLayout.s(
                                    context,
                                    AppConstants.defaultPadding,
                                  ),
                                ),
                                CreateNewSection(
                                  isBusy: isBusy,
                                  onVideoTap: _openVideoEntry,
                                  onPhotoTap: _openPhotoEntry,
                                  onCollageTap: () =>
                                      unawaited(_openCollageEntry()),
                                ),
                                SizedBox(
                                  height: AdaptiveLayout.sectionGap(context),
                                ),
                                WhatsNewSection(
                                  onAddSticker: (stickerId) async {
                                    ref
                                        .read(pendingStickerIdProvider.notifier)
                                        .state = stickerId;
                                    await _openVideoEntry();
                                  },
                                ),
                                if (projects.isNotEmpty) ...[
                                  SizedBox(
                                    height: AdaptiveLayout.s(
                                      context,
                                      AppConstants.defaultPadding,
                                    ),
                                  ),
                                  RecentProjectsSection(
                                    projects: projects,
                                    onRename: _renameProject,
                                    onDelete: _confirmDelete,
                                  ),
                                ],
                                SizedBox(
                                  height: AdaptiveLayout.s(
                                    context,
                                    AppConstants.defaultPadding,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
