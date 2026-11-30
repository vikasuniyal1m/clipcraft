// Subscribe feed — creator cards with subscribe actions.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/utils/adaptive_layout.dart';
import '../../../core/widgets/loading_indicator.dart';
import '../../projects/models/canvas_preset.dart';
import '../../projects/providers/project_action_provider.dart';
import '../../projects/providers/projects_provider.dart';
import '../../projects/widgets/editor_home_background.dart';
import '../models/subscription_item.dart';
import '../providers/subscription_provider.dart';

/// Subscribe feed screen.
class SubscribeScreen extends ConsumerStatefulWidget {
  /// Creates the subscribe screen.
  const SubscribeScreen({super.key});

  @override
  ConsumerState<SubscribeScreen> createState() => _SubscribeScreenState();
}

class _SubscribeScreenState extends ConsumerState<SubscribeScreen> {
  bool _busy = false;

  Future<void> _onSubscribe(SubscriptionItem item) async {
    if (_busy) return;
    setState(() => _busy = true);

    final updated = ref
        .read(subscriptionFeedProvider.notifier)
        .toggleSubscription(item.id);

    // Unsubscribing only toggles state; don't create a project for it.
    if (!updated.isSubscribed) {
      if (mounted) setState(() => _busy = false);
      return;
    }

    final project = await ref
        .read(projectActionProvider.notifier)
        .createProject(
          name: updated.videoTitle,
          canvasPreset: CanvasPreset.portrait916,
        );

    if (!mounted) return;
    setState(() => _busy = false);

    if (project != null) {
      ref.invalidate(projectsListProvider);
      if (mounted) {
        context.push(AppRoutes.editorPath(project.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final items = ref.watch(subscriptionFeedProvider);

    return Scaffold(
      backgroundColor: home.pageBackgroundGradientEnd,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: EditorHomeBackground()),
          SafeArea(
            child: _busy
                ? const LoadingIndicator()
                : AdaptivePageBody(
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return _SubscriptionCard(
                          item: item,
                          onSubscribe: () => _onSubscribe(item),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SubscriptionCard extends StatelessWidget {
  const _SubscriptionCard({
    required this.item,
    required this.onSubscribe,
  });

  final SubscriptionItem item;
  final VoidCallback onSubscribe;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: home.createCardColor,
        borderRadius: BorderRadius.circular(home.createCardRadius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onSubscribe,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: CachedNetworkImage(
                    imageUrl: item.thumbnailUrl,
                    width: 96,
                    height: 96,
                    fit: BoxFit.cover,
                    memCacheWidth: 192,
                    placeholder: (context, url) => Container(
                      width: 96,
                      height: 96,
                      color: home.actionVideoColor.withValues(alpha: 0.25),
                    ),
                    errorWidget: (context, url, error) => Container(
                      width: 96,
                      height: 96,
                      color: home.actionVideoColor.withValues(alpha: 0.25),
                      child: Icon(Icons.play_arrow_rounded,
                          color: home.brandTextColor),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.creatorName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: home.brandTextColor,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        item.videoTitle,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: home.actionLabelColor,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton(
                  onPressed: onSubscribe,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: item.isSubscribed
                        ? home.actionLabelColor.withValues(alpha: 0.18)
                        : home.actionVideoColor,
                    foregroundColor: item.isSubscribed
                        ? home.actionVideoColor
                        : home.actionIconColor,
                  ),
                  child: Text(
                    item.isSubscribed ? 'Subscribed' : 'Subscribe',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
