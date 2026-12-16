// Recent projects horizontal strip on the editor home screen.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/utils/adaptive_layout.dart';
import '../models/editor_project.dart';

/// Lists saved drafts below What's New.
class RecentProjectsSection extends StatelessWidget {
  /// Creates the section.
  const RecentProjectsSection({
    super.key,
    required this.projects,
    required this.onRename,
    required this.onDelete,
  });

  final List<EditorProject> projects;
  final void Function(EditorProject project) onRename;
  final void Function(EditorProject project) onDelete;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'RECENT PROJECTS',
          style: home.sectionLabelStyle(textTheme),
        ),
        SizedBox(height: AdaptiveLayout.s(context, 12)),
        SizedBox(
          height: AdaptiveLayout.recentStripHeight(context),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: projects.length,
            separatorBuilder: (_, _) =>
                SizedBox(width: AdaptiveLayout.s(context, 12)),
            itemBuilder: (context, index) {
              final project = projects[index];
              return _RecentProjectCard(
                project: project,
                onTap: () => context.push(AppRoutes.editorPath(project.id)),
                onRename: () => onRename(project),
                onDelete: () => onDelete(project),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _RecentProjectCard extends StatelessWidget {
  const _RecentProjectCard({
    required this.project,
    required this.onTap,
    required this.onRename,
    required this.onDelete,
  });

  /// Thumb paths are stable; cache exists checks so scroll rebuilds skip disk I/O.
  static final Map<String, bool> _thumbExists = <String, bool>{};

  /// Only positive results are cached, so a thumb generated later is picked up.
  static bool _exists(String path) {
    if (_thumbExists[path] == true) return true;
    final exists = File(path).existsSync();
    if (exists) _thumbExists[path] = true;
    return exists;
  }

  final EditorProject project;
  final VoidCallback onTap;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final textTheme = Theme.of(context).textTheme;
    final cover = project.coverThumbnailPath?.trim();
    final thumb = (cover != null && cover.isNotEmpty)
        ? cover
        : (project.videoClips.isNotEmpty
            ? project.videoClips.first.thumbnailPath
            : null);
    final thumbFile =
        thumb != null && thumb.isNotEmpty ? File(thumb) : null;
    final hasThumb = thumbFile != null && _exists(thumbFile.path);
    final clipCount = project.videoClips.length;
    final cardWidth = AdaptiveLayout.recentCardWidth(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheWidth = (cardWidth * dpr).round().clamp(128, 640);

    return SizedBox(
      width: cardWidth,
      child: Material(
        color: home.createCardColor,
        borderRadius: BorderRadius.circular(
          AdaptiveLayout.s(context, home.featureCardRadius),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: hasThumb
                    ? RepaintBoundary(
                        child: Image.file(
                          thumbFile,
                          fit: BoxFit.cover,
                          cacheWidth: cacheWidth,
                          filterQuality: FilterQuality.low,
                          gaplessPlayback: true,
                          errorBuilder: (_, _, _) {
                            _thumbExists[thumbFile.path] = false;
                            return _placeholderIcon(home);
                          },
                        ),
                      )
                    : _placeholderIcon(home),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppConstants.compactPadding / 2,
                  8,
                  4,
                  8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            project.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelLarge?.copyWith(
                              color: home.brandTextColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '$clipCount clip${clipCount == 1 ? '' : 's'}',
                            style: textTheme.bodySmall?.copyWith(
                              color: home.actionLabelColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PopupMenuButton<_ProjectMenuAction>(
                      icon: Icon(
                        Icons.more_vert,
                        size: 18,
                        color: home.actionLabelColor,
                      ),
                      padding: EdgeInsets.zero,
                      onSelected: (action) {
                        switch (action) {
                          case _ProjectMenuAction.rename:
                            onRename();
                          case _ProjectMenuAction.delete:
                            onDelete();
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: _ProjectMenuAction.rename,
                          child: Text('Rename'),
                        ),
                        PopupMenuItem(
                          value: _ProjectMenuAction.delete,
                          child: Text('Delete'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _placeholderIcon(EditorHomeTheme home) {
  return ColoredBox(
    color: home.pageBackground.withValues(alpha: 0.35),
    child: Center(
      child: Icon(
        Icons.movie_creation_outlined,
        size: 36,
        color: home.actionVideoColor,
      ),
    ),
  );
}

enum _ProjectMenuAction { rename, delete }
