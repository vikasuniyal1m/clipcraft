// Shared compact tool panel chrome — themed to [EditorHomeTheme].

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../providers/editor_playback_provider.dart';

/// Compact branded surface for Canvas / Audio / Crop / Music inline panels.
///
/// Reuse this for every editor tool panel so chrome (title, ✓, card, theme)
/// stays consistent. Put [SafeArea] *outside* the fixed [height] so content
/// never overflows by inset pixels.
class EditorToolPanelShell extends StatelessWidget {
  const EditorToolPanelShell({
    super.key,
    required this.title,
    required this.onConfirm,
    required this.child,
    this.height = 112,
    this.onBack,
  });

  final String title;
  final VoidCallback onConfirm;
  final Widget child;

  /// When set, shows a leading back control (e.g. Music → Audio).
  final VoidCallback? onBack;

  /// Content height (header + body). Bottom safe inset is applied outside.
  final double height;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return Material(
      color: Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: home.createCardColor.withValues(alpha: 0.94),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          boxShadow: [
            BoxShadow(
              color: home.cardShadowColor.withValues(alpha: 0.35),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: height,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 36,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (onBack != null)
                        Positioned(
                          left: 0,
                          child: IconButton(
                            tooltip: 'Back',
                            visualDensity: VisualDensity.compact,
                            onPressed: onBack,
                            icon: Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 18,
                              color: home.actionLabelColor,
                            ),
                          ),
                        ),
                      Text(
                        title,
                        style: home
                            .sectionLabelStyle(Theme.of(context).textTheme)
                            .copyWith(
                              fontSize: 14,
                              color: home.brandTextColor,
                            ),
                      ),
                      Positioned(
                        right: 0,
                        child: IconButton(
                          tooltip: 'Done',
                          visualDensity: VisualDensity.compact,
                          onPressed: onConfirm,
                          icon: Icon(
                            Icons.check_rounded,
                            color: home.linkTextColor,
                            size: 24,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Floating play control over the preview (shown while tool panels are open).
class EditorPreviewPlayButton extends ConsumerWidget {
  const EditorPreviewPlayButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(editorPlaybackProvider);

    return Material(
      color: Colors.white.withValues(alpha: 0.28),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: playback.isReady
            ? () => ref.read(editorPlaybackProvider.notifier).togglePlayPause()
            : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Icon(
            playback.isPlaying
                ? Icons.pause_rounded
                : Icons.play_arrow_rounded,
            size: 40,
            color: playback.isReady
                ? Colors.white
                : Colors.white.withValues(alpha: 0.4),
          ),
        ),
      ),
    );
  }
}
