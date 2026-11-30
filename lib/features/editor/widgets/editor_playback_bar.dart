// Compact playback row — play only (undo/redo/preview live on the top bar).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../providers/editor_playback_provider.dart';

/// Slim play control under the preview. Split / undo / redo / fullscreen
/// live elsewhere (clip panels + top bar) so this row stays short.
class EditorPlaybackBar extends ConsumerWidget {
  const EditorPlaybackBar({
    super.key,
    this.onSplit,
    this.canUndo = false,
    this.canRedo = false,
    this.onUndo,
    this.onRedo,
    this.immersivePreview = false,
    this.onToggleImmersivePreview,
  });

  /// Kept for call-site compatibility; unused (split is in clip panels).
  final VoidCallback? onSplit;
  final bool canUndo;
  final bool canRedo;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final bool immersivePreview;
  final VoidCallback? onToggleImmersivePreview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = context.editorHomeTheme;
    final flags = ref.watch(
      editorPlaybackProvider.select(
        (s) => (isReady: s.isReady, isPlaying: s.isPlaying),
      ),
    );
    final playActive = flags.isReady || flags.isPlaying;

    return SizedBox(
      height: 36,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            // Trailing play keeps left space free for the filmstrip feel.
            const Spacer(),
            IconButton(
              tooltip: flags.isPlaying ? 'Pause' : 'Play',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 36, height: 36),
              onPressed: () =>
                  ref.read(editorPlaybackProvider.notifier).togglePlayPause(),
              icon: Icon(
                flags.isPlaying
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                size: 28,
                color: playActive
                    ? home.brandTextColor
                    : home.actionLabelColor.withValues(alpha: 0.55),
              ),
            ),
            if (immersivePreview) ...[
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Exit full preview',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints.tightFor(width: 36, height: 36),
                onPressed: onToggleImmersivePreview,
                icon: Icon(
                  Icons.fullscreen_exit_rounded,
                  size: 22,
                  color: home.actionLabelColor,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
