// Shared compact tool panel chrome — themed to [EditorHomeTheme].

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../providers/editor_playback_provider.dart';
import '../utils/editor_ui_scale.dart';
import 'editor_studio_chrome.dart';

/// Compact branded surface for Canvas / Audio / Crop / Music inline panels.
///
/// Reuse this for every editor tool panel so chrome (title, ✓, card, theme)
/// stays consistent. Put [SafeArea] *outside* the fixed [height] so content
/// never overflows by inset pixels.
///
/// Pass [height] for a fixed panel (auto-scaled per device), or leave it
/// null to fill the parent (use inside [Expanded] / fixed dock).
class EditorToolPanelShell extends StatelessWidget {
  const EditorToolPanelShell({
    super.key,
    required this.title,
    required this.onConfirm,
    required this.child,
    this.height = 112,
    this.onBack,
    this.trailingActions = const [],
  });

  final String title;
  final VoidCallback onConfirm;
  final Widget child;

  /// When set, shows a leading back control (e.g. Music → Audio).
  final VoidCallback? onBack;

  /// Optional compact action icons shown immediately before the Done check.
  final List<Widget> trailingActions;

  /// Design-pixel content height (header + body). Scaled via [editorScaled].
  /// Null = expand to fill parent.
  final double? height;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final headerH = editorScaled(context, 38);
    final scaledHeight =
        height == null ? null : editorScaled(context, height!);

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: headerH,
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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 44),
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: home
                      .sectionLabelStyle(Theme.of(context).textTheme)
                      .copyWith(
                        fontSize: 14,
                        color: home.brandTextColor,
                      ),
                ),
              ),
              Positioned(
                right: 0,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ...trailingActions,
                    IconButton(
                      tooltip: 'Done',
                      visualDensity: VisualDensity.compact,
                      onPressed: onConfirm,
                      icon: Icon(
                        Icons.check_rounded,
                        color: home.linkTextColor,
                        size: 24,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ClipRect(child: child),
        ),
      ],
    );

    return Material(
      color: Colors.transparent,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: kEditorStudioSurface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
          border: Border(
            top: BorderSide(color: kEditorStudioDivider, width: 1),
          ),
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          child: scaledHeight == null
              ? body
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final effectiveH = constraints.maxHeight.isFinite
                        ? math.min(scaledHeight, constraints.maxHeight)
                        : scaledHeight;
                    return SizedBox(height: effectiveH, child: body);
                  },
                ),
        ),
      ),
    );
  }
}

/// Minimum height reserved for the timeline when paired with a compact panel.
const double _kMinReservedTimelineHeight = 96;

/// Content-sized panel + timeline stack for the editor bottom dock.
///
/// When the parent caps height, the timeline is given only the leftover
/// space after the panel — never overflows. When unconstrained, sizes to
/// content (preview stays dominant).
class EditorDockColumn extends StatelessWidget {
  const EditorDockColumn({
    super.key,
    this.panel,
    this.timeline,
    this.panelFlex = 2,
    this.timelineFlex = 3,
    this.expandPanel = false,
  });

  final Widget? panel;
  final Widget? timeline;
  final int panelFlex;
  final int timelineFlex;

  /// When true, [panel] is [Expanded] (use with fill dock + height: null shell).
  final bool expandPanel;

  @override
  Widget build(BuildContext context) {
    if (panel != null && timeline == null) return panel!;
    if (panel == null && timeline != null) return timeline!;
    if (panel == null && timeline == null) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxH = constraints.maxHeight;
        final bounded = maxH.isFinite;

        if (!bounded) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [panel!, timeline!],
          );
        }

        if (expandPanel) {
          return SizedBox(
            height: maxH,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: panelFlex, child: panel!),
                Expanded(
                  flex: timelineFlex,
                  child: ClipRect(child: timeline!),
                ),
              ],
            ),
          );
        }

        // Compact: cap the panel so it never overflows or crushes the timeline
        // to zero height on compact viewports.
        final reservedTimeline =
            math.min(_kMinReservedTimelineHeight, maxH * 0.40);
        final maxPanelH = math.max(0.0, maxH - reservedTimeline);
        return SizedBox(
          height: maxH,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxPanelH),
                child: panel!,
              ),
              Expanded(child: ClipRect(child: timeline!)),
            ],
          ),
        );
      },
    );
  }
}

/// Floating play control over the preview (shown while tool panels are open).
class EditorPreviewPlayButton extends ConsumerWidget {
  const EditorPreviewPlayButton({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final flags = ref.watch(
      editorPlaybackProvider.select(
        (s) => (isReady: s.isReady, isPlaying: s.isPlaying),
      ),
    );
    final playActive = flags.isReady || flags.isPlaying;
    final pad = compact ? 8.0 : 16.0;
    final iconSize = compact ? 26.0 : 40.0;

    return Material(
      color: Colors.black.withValues(alpha: compact ? 0.35 : 0.0),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () =>
            ref.read(editorPlaybackProvider.notifier).togglePlayPause(),
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: compact ? 0.22 : 0.28),
            boxShadow: compact
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.18),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Padding(
            padding: EdgeInsets.all(pad),
            child: Icon(
              flags.isPlaying
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              size: iconSize,
              color: playActive
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.55),
            ),
          ),
        ),
      ),
    );
  }
}
