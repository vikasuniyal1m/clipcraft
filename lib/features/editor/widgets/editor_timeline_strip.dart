// Horizontal timeline strip showing imported clip thumbnails.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../projects/models/video_clip.dart';
import '../providers/editor_provider.dart';

/// Scrollable row of clip thumbnails; updates [selectedClipIndexProvider].
class EditorTimelineStrip extends ConsumerWidget {
  /// Creates a timeline for [projectId] clips.
  const EditorTimelineStrip({
    super.key,
    required this.projectId,
    required this.clips,
  });

  /// Current project id (for selection provider scope).
  final String projectId;

  /// Clips rendered left-to-right in timeline order.
  final List<VideoClip> clips;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedIndex = ref.watch(selectedClipIndexProvider(projectId));
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (clips.isEmpty) {
      return Center(
        child: Text(
          'Import videos to build your timeline',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      itemCount: clips.length,
      separatorBuilder: (context, index) => const SizedBox(width: 8),
      itemBuilder: (context, index) {
        final clip = clips[index];
        final isSelected = index == selectedIndex;
        return GestureDetector(
          onTap: () {
            ref.read(selectedClipIndexProvider(projectId).notifier).state =
                index;
          },
          child: AnimatedContainer(
            duration: AppConstants.shortAnimation,
            width: 96,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppConstants.defaultRadius),
              border: Border.all(
                color: isSelected
                    ? colorScheme.primary
                    : colorScheme.outlineVariant,
                width: isSelected ? 2 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _ClipThumbnail(clip: clip),
                ),
                Padding(
                  padding: const EdgeInsets.all(6),
                  child: Text(
                    _formatDuration(clip.visibleDurationMs),
                    style: theme.textTheme.labelSmall,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static String _formatDuration(int ms) {
    final totalSeconds = ms ~/ 1000;
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(1, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }
}

class _ClipThumbnail extends StatelessWidget {
  const _ClipThumbnail({required this.clip});

  final VideoClip clip;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final thumbPath = clip.thumbnailPath;

    if (thumbPath != null && File(thumbPath).existsSync()) {
      return Image.file(
        File(thumbPath),
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) =>
            _PlaceholderIcon(colorScheme: colorScheme),
      );
    }

    return _PlaceholderIcon(colorScheme: colorScheme);
  }
}

class _PlaceholderIcon extends StatelessWidget {
  const _PlaceholderIcon({required this.colorScheme});

  final ColorScheme colorScheme;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: colorScheme.surfaceContainerHigh,
      child: Icon(
        Icons.videocam_outlined,
        color: colorScheme.onSurfaceVariant,
      ),
    );
  }
}
