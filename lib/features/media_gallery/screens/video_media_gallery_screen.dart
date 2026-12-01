// Full-screen Album + Material picker for new video projects.
// Full-page doodles (same as home) — content floats transparently on top.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:video_player/video_player.dart';

import '../../../core/api/api_result.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/widgets/loading_indicator.dart';
import '../../editor/providers/editor_provider.dart';
import '../../projects/models/canvas_preset.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/providers/project_action_provider.dart';
import '../../projects/providers/projects_provider.dart';
import '../../projects/widgets/editor_home_background.dart';
import '../constants/media_gallery_constants.dart';
import '../widgets/album_gallery_panel.dart';
import '../widgets/gallery_chrome.dart';
import '../widgets/material_gallery_panel.dart';

/// InShot-style media gallery for new video projects.
class VideoMediaGalleryScreen extends ConsumerStatefulWidget {
  const VideoMediaGalleryScreen({super.key});

  @override
  ConsumerState<VideoMediaGalleryScreen> createState() =>
      _VideoMediaGalleryScreenState();
}

class _VideoMediaGalleryScreenState
    extends ConsumerState<VideoMediaGalleryScreen> {
  GallerySourceTab _sourceTab = GallerySourceTab.album;
  AlbumMediaFilter _albumFilter = AlbumMediaFilter.all;
  bool _busy = false;

  Future<void> _createProjectAndOpen({
    required Future<EditorProject?> Function(EditorProject project) prepare,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);

    final project = await ref.read(projectActionProvider.notifier).createProject(
          name: 'Untitled',
          canvasPreset: CanvasPreset.portrait916,
        );
    if (!mounted) return;
    if (project == null) {
      setState(() => _busy = false);
      return;
    }

    EditorProject? ready;
    try {
      ready = await prepare(project);
    } catch (_) {
      ready = null;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (ready != null) {
      ref.invalidate(projectsListProvider);
      context.pushReplacement(AppRoutes.editorPath(ready.id));
    } else {
      // Don't leave a half-created, empty project behind after a failed import.
      await ref.read(projectActionProvider.notifier).deleteProject(project.id);
      ref.invalidate(projectsListProvider);
    }
  }

  /// Picks a canvas matching the source video's own orientation, so a
  /// horizontal recording opens into a horizontal canvas instead of always
  /// being forced into the portrait default.
  Future<CanvasPreset> _canvasPresetForVideo(String sourcePath) async {
    final controller = VideoPlayerController.file(File(sourcePath));
    try {
      await controller.initialize();
      final size = controller.value.size;
      if (size.width <= 0 || size.height <= 0) {
        return CanvasPreset.portrait916;
      }
      return size.width > size.height
          ? CanvasPreset.landscape169
          : CanvasPreset.portrait916;
    } catch (_) {
      return CanvasPreset.portrait916;
    } finally {
      await controller.dispose();
    }
  }

  Future<void> _onAlbumVideo(AssetEntity asset) async {
    await _createProjectAndOpen(prepare: (project) async {
      final file = await asset.file;
      if (file == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not read video file.')),
          );
        }
        await ref.read(projectActionProvider.notifier).deleteProject(project.id);
        return null;
      }

      final importResult = await ref
          .read(mediaImportRepositoryProvider)
          .importVideoFromPath(
            projectId: project.id,
            sourcePath: file.path,
            displayName: asset.title ?? 'video',
            existingClips: const [],
          );

      switch (importResult) {
        case Failure(:final message):
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(message)),
            );
          }
          await ref.read(projectActionProvider.notifier).deleteProject(project.id);
          return null;
        case Success(:final data):
          final preset = await _canvasPresetForVideo(data.sourcePath);
          final updated = project.copyWith(
            videoClips: [data],
            canvas: ProjectCanvas.fromPreset(preset),
          );
          final save = await ref
              .read(projectRepositoryProvider)
              .saveProject(updated);
          switch (save) {
            case Success(:final data):
              ref.invalidate(projectsListProvider);
              return data;
            case Failure():
              await ref
                  .read(projectActionProvider.notifier)
                  .deleteProject(project.id);
              return null;
          }
      }
    });
  }

  Future<void> _onSystemVideoPicked(String path, String displayName) async {
    await _createProjectAndOpen(prepare: (project) async {
      final importResult = await ref
          .read(mediaImportRepositoryProvider)
          .importVideoFromPath(
            projectId: project.id,
            sourcePath: path,
            displayName: displayName,
            existingClips: const [],
          );

      switch (importResult) {
        case Failure(:final message):
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(message)),
            );
          }
          await ref.read(projectActionProvider.notifier).deleteProject(project.id);
          return null;
        case Success(:final data):
          final preset = await _canvasPresetForVideo(data.sourcePath);
          final updated = project.copyWith(
            videoClips: [data],
            canvas: ProjectCanvas.fromPreset(preset),
          );
          final save = await ref
              .read(projectRepositoryProvider)
              .saveProject(updated);
          switch (save) {
            case Success(:final data):
              ref.invalidate(projectsListProvider);
              return data;
            case Failure():
              await ref
                  .read(projectActionProvider.notifier)
                  .deleteProject(project.id);
              return null;
          }
      }
    });
  }

  void _onAlbumPhoto(AssetEntity asset) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Pick a video for video projects, or use Photo editor.'),
      ),
    );
  }

  void _onMaterialClip(MaterialClipItem _) {
    // Material clips aren't wired into projects yet; don't create an empty one.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Material clips are coming soon.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final width = MediaQuery.sizeOf(context).width;
    final pagePad = GalleryLayout.pagePaddingForWidth(width);

    return Scaffold(
      backgroundColor: home.pageBackgroundGradientEnd,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Full-page doodles — always visible behind content / empty areas.
          const Positioned.fill(child: EditorHomeBackground()),
          SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: pagePad,
                  child: _GalleryHeader(
                    sourceTab: _sourceTab,
                    albumFilter: _albumFilter,
                    onSourceChanged: (tab) => setState(() => _sourceTab = tab),
                    onAlbumFilterChanged: (f) =>
                        setState(() => _albumFilter = f),
                    onClose: () => context.pop(),
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: _busy
                      ? const LoadingIndicator()
                      : _sourceTab == GallerySourceTab.album
                          ? AlbumGalleryPanel(
                              filter: _albumFilter,
                              onVideoSelected: _onAlbumVideo,
                              onPhotoSelected: _onAlbumPhoto,
                              onSystemVideoPicked: _onSystemVideoPicked,
                            )
                          : MaterialGalleryPanel(
                              onClipSelected: _onMaterialClip,
                            ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Top chrome: close + ALBUM/MATERIAL + optional VIDEO/PHOTO/ALL.
class _GalleryHeader extends StatelessWidget {
  const _GalleryHeader({
    required this.sourceTab,
    required this.albumFilter,
    required this.onSourceChanged,
    required this.onAlbumFilterChanged,
    required this.onClose,
  });

  final GallerySourceTab sourceTab;
  final AlbumMediaFilter albumFilter;
  final ValueChanged<GallerySourceTab> onSourceChanged;
  final ValueChanged<AlbumMediaFilter> onAlbumFilterChanged;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Material(
              color: home.createCardColor.withValues(alpha: 0.88),
              shape: const CircleBorder(),
              elevation: 1,
              shadowColor: home.cardShadowColor,
              clipBehavior: Clip.antiAlias,
              child: IconButton(
                tooltip: 'Close',
                onPressed: onClose,
                icon: Icon(Icons.close_rounded, color: home.brandTextColor),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Row(
                children: [
                  GalleryUnderlineTab(
                    label: 'ALBUM',
                    selected: sourceTab == GallerySourceTab.album,
                    emphasize: true,
                    onTap: () => onSourceChanged(GallerySourceTab.album),
                  ),
                  const SizedBox(width: 24),
                  GalleryUnderlineTab(
                    label: 'MATERIAL',
                    selected: sourceTab == GallerySourceTab.material,
                    emphasize: true,
                    onTap: () => onSourceChanged(GallerySourceTab.material),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (sourceTab == GallerySourceTab.album) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              GalleryUnderlineTab(
                label: 'VIDEO',
                selected: albumFilter == AlbumMediaFilter.video,
                onTap: () => onAlbumFilterChanged(AlbumMediaFilter.video),
              ),
              const SizedBox(width: 18),
              GalleryUnderlineTab(
                label: 'PHOTO',
                selected: albumFilter == AlbumMediaFilter.photo,
                onTap: () => onAlbumFilterChanged(AlbumMediaFilter.photo),
              ),
              const SizedBox(width: 18),
              GalleryUnderlineTab(
                label: 'ALL',
                selected: albumFilter == AlbumMediaFilter.all,
                onTap: () => onAlbumFilterChanged(AlbumMediaFilter.all),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
