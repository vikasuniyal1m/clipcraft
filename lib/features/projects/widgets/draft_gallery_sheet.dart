// Draft gallery — grid of saved video drafts.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/widgets/custom_dialog.dart';
import '../../../core/widgets/custom_text_field.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/loading_indicator.dart';
import '../models/editor_project.dart';
import '../providers/project_action_provider.dart';
import '../providers/projects_provider.dart';
import 'draft_menu.dart';

/// Full draft gallery opened from the Video entry sheet.
class DraftGallerySheet extends ConsumerWidget {
  /// Creates the draft gallery sheet.
  const DraftGallerySheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = context.editorHomeTheme;
    final theme = Theme.of(context);
    final projectsAsync = ref.watch(projectsListProvider);
    final isBusy = ref.watch(projectActionProvider).isLoading;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Drafts', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppConstants.compactPadding),
        SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.55,
          child: projectsAsync.when(
            loading: () => const LoadingIndicator(),
            error: (error, _) => Center(
              child: Text(
                error.toString(),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
            data: (projects) {
              if (projects.isEmpty) {
                return const EmptyStateWidget(
                  message: 'No drafts yet.\nStart a new video project.',
                  icon: Icons.video_library_outlined,
                );
              }

              return GridView.builder(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.82,
                ),
                itemCount: projects.length,
                itemBuilder: (context, index) {
                  return _DraftTile(
                    project: projects[index],
                    isBusy: isBusy,
                    onOpen: () => Navigator.of(context).pop(projects[index]),
                  );
                },
              );
            },
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Tap a draft to continue editing',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: home.actionLabelColor,
          ),
        ),
      ],
    );
  }
}

class _DraftTile extends ConsumerStatefulWidget {
  const _DraftTile({
    required this.project,
    required this.isBusy,
    required this.onOpen,
  });

  final EditorProject project;
  final bool isBusy;
  final VoidCallback onOpen;

  @override
  ConsumerState<_DraftTile> createState() => _DraftTileState();
}

class _DraftTileState extends ConsumerState<_DraftTile> {
  Future<void> _showMenu() async {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;

    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final offset = box.localToGlobal(Offset.zero);
    final position = RelativeRect.fromRect(
      Rect.fromLTWH(
        offset.dx + box.size.width - 160,
        offset.dy + 36,
        160,
        0,
      ),
      Offset.zero & overlay.size,
    );

    final action = await showDraftActionsMenu(
      context: context,
      position: position,
    );
    if (!mounted || action == null) return;

    switch (action) {
      case 'rename':
        await _rename();
      case 'copy':
        await ref.read(projectActionProvider.notifier).copyProject(widget.project.id);
      case 'delete':
        await _delete();
    }
  }

  Future<void> _rename() async {
    final controller = TextEditingController(text: widget.project.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Rename draft'),
          content: CustomTextField(
            label: 'Name',
            controller: controller,
            textInputAction: TextInputAction.done,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (newName == null || newName.isEmpty || !mounted) return;
    await ref.read(projectActionProvider.notifier).renameProject(
          id: widget.project.id,
          name: newName,
        );
  }

  Future<void> _delete() async {
    final confirmed = await showCustomDialog(
      context: context,
      title: 'Delete draft?',
      message:
          '"${widget.project.name}" will be removed from this device.',
      confirmLabel: 'Delete',
      cancelLabel: 'Cancel',
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    await ref.read(projectActionProvider.notifier).deleteProject(widget.project.id);
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final theme = Theme.of(context);
    final clipCount = widget.project.videoClips.length;
    final thumb = widget.project.videoClips.isNotEmpty
        ? widget.project.videoClips.first.thumbnailPath
        : null;

    return Material(
      color: home.createCardColor,
      borderRadius: BorderRadius.circular(home.featureCardRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.isBusy ? null : widget.onOpen,
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: thumb != null && File(thumb).existsSync()
                      ? Image.file(
                          File(thumb),
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) =>
                              _ThumbFallback(home: home),
                        )
                      : _ThumbFallback(home: home),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 36, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.project.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: home.brandTextColor,
                        ),
                      ),
                      Text(
                        '$clipCount clip${clipCount == 1 ? '' : 's'}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: home.actionLabelColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Positioned(
              top: 4,
              right: 4,
              child: IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: widget.isBusy ? null : _showMenu,
                icon: Icon(
                  Icons.more_vert,
                  color: home.brandTextColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThumbFallback extends StatelessWidget {
  const _ThumbFallback({required this.home});

  final EditorHomeTheme home;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: home.pageBackgroundGradientStart.withValues(alpha: 0.45),
      child: Center(
        child: Icon(
          Icons.movie_creation_outlined,
          size: 36,
          color: home.actionVideoColor,
        ),
      ),
    );
  }
}
