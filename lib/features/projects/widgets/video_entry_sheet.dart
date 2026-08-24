// Video tap entry — New project or open draft gallery.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/widgets/custom_bottom_sheet.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/providers/projects_provider.dart';
import 'draft_gallery_sheet.dart';

/// Opens the Video entry sheet (New / Draft).
Future<EditorProject?> showVideoEntrySheet({
  required BuildContext context,
  required WidgetRef ref,
}) {
  return showCustomBottomSheet<EditorProject>(
    context: context,
    isScrollControlled: true,
    child: const VideoEntrySheet(),
  );
}

/// New vs Draft chooser shown when Video is tapped.
class VideoEntrySheet extends ConsumerWidget {
  /// Creates the video entry sheet.
  const VideoEntrySheet({super.key});

  Future<void> _openNew(BuildContext context) async {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    final project = await router.push<EditorProject>(AppRoutes.videoMediaGallery);
    if (project != null) {
      router.push(AppRoutes.editorPath(project.id));
    }
  }

  Future<void> _openDraftGallery(BuildContext context) async {
    final selected = await showCustomBottomSheet<EditorProject>(
      context: context,
      isScrollControlled: true,
      child: const DraftGallerySheet(),
    );
    if (!context.mounted || selected == null) return;
    Navigator.of(context).pop(selected);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = context.editorHomeTheme;
    final theme = Theme.of(context);
    final draftCount = ref.watch(projectsListProvider).maybeWhen(
          data: (projects) => projects.length,
          orElse: () => 0,
        );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Video', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppConstants.defaultPadding),
        _EntryOptionCard(
          title: 'New',
          subtitle: 'Start a fresh video project',
          icon: Icons.add_circle_outline,
          accentColor: home.actionVideoColor,
          onTap: () => _openNew(context),
        ),
        const SizedBox(height: AppConstants.compactPadding),
        Text(
          'DRAFT',
          style: home.sectionLabelStyle(theme.textTheme),
        ),
        const SizedBox(height: 8),
        Material(
          color: home.createCardColor,
          borderRadius: BorderRadius.circular(home.createCardRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _openDraftGallery(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.compactPadding,
                vertical: 14,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.folder_copy_outlined,
                        color: home.actionPhotoColor,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Open draft gallery',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: home.brandTextColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        '$draftCount',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: home.linkTextColor,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'item${draftCount == 1 ? '' : 's'} in draft',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: home.actionLabelColor,
                        ),
                      ),
                      const Spacer(),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 28,
                        color: home.linkTextColor,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _EntryOptionCard extends StatelessWidget {
  const _EntryOptionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final theme = Theme.of(context);

    return Material(
      color: home.createCardColor,
      borderRadius: BorderRadius.circular(home.createCardRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppConstants.compactPadding),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: home.actionIconColor),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: home.brandTextColor,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: home.actionLabelColor,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: home.linkTextColor),
            ],
          ),
        ),
      ),
    );
  }
}
