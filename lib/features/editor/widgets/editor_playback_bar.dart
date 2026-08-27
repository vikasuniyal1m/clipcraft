// InShot-style playback row — themed to [EditorHomeTheme].

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../providers/editor_playback_provider.dart';

/// Controls under the preview (matches InShot play row).
class EditorPlaybackBar extends ConsumerWidget {
  const EditorPlaybackBar({super.key, this.onSplit});

  final VoidCallback? onSplit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = context.editorHomeTheme;
    final playback = ref.watch(editorPlaybackProvider);
    final mutedIcon = home.actionLabelColor.withValues(alpha: 0.4);
    // Always tappable so a stuck scrub/lock can be recovered via toggle.
    final playActive = playback.isReady || playback.isPlaying;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Undo',
            onPressed: null,
            icon: Icon(Icons.undo_rounded, color: mutedIcon),
          ),
          IconButton(
            tooltip: 'Redo',
            onPressed: null,
            icon: Icon(Icons.redo_rounded, color: mutedIcon),
          ),
          const Spacer(),
          IconButton(
            tooltip: playback.isPlaying ? 'Pause' : 'Play',
            onPressed: () =>
                ref.read(editorPlaybackProvider.notifier).togglePlayPause(),
            icon: Icon(
              playback.isPlaying
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              size: 36,
              color: playActive
                  ? home.brandTextColor
                  : home.actionLabelColor.withValues(alpha: 0.55),
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Split',
            onPressed: onSplit,
            icon: Icon(
              Icons.call_split_rounded,
              color: onSplit == null
                  ? home.actionLabelColor.withValues(alpha: 0.35)
                  : home.actionLabelColor,
            ),
          ),
          IconButton(
            tooltip: 'Fit canvas',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Full preview coming soon')),
              );
            },
            icon: Icon(Icons.fullscreen_rounded, color: home.actionLabelColor),
          ),
        ],
      ),
    );
  }
}
