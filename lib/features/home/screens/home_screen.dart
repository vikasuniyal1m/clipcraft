// Home screen — reference UI for the Riverpod AsyncValue pattern.
//
// Watches [postsProvider] and maps states to core widgets:
// loading → LoadingIndicator, error → ErrorStateWidget (+ retry),
// empty list → EmptyStateWidget, data → ListView.builder (lazy).

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_result.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/widgets/custom_app_bar.dart';
import '../../../core/widgets/empty_state_widget.dart';
import '../../../core/widgets/error_state_widget.dart';
import '../../../core/widgets/loading_indicator.dart';
import '../../auth/providers/auth_provider.dart';
import '../models/post_model.dart';
import '../providers/home_provider.dart';

/// Uniform ListTile row height for [itemExtent] (title + subtitle + padding).
const double _kPostTileExtent = 88;

/// Displays the posts list driven by [postsProvider].
///
/// Copy this screen structure for new features: watch an AsyncNotifier
/// provider, then branch on loading / error / data.
class HomeScreen extends ConsumerStatefulWidget {
  /// Creates the home screen.
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(analyticsServiceProvider).logScreenView('home');
    });
  }

  @override
  Widget build(BuildContext context) {
    final postsAsync = ref.watch(postsProvider);

    return Scaffold(
      appBar: CustomAppBar(
        title: 'Home',
        actions: [
          if (kDebugMode)
            IconButton(
              tooltip: 'Test Crashlytics crash',
              onPressed: () async {
                // Enable collection for this deliberate test crash even in debug.
                await FirebaseCrashlytics.instance
                    .setCrashlyticsCollectionEnabled(true);
                FirebaseCrashlytics.instance.crash();
              },
              icon: const Icon(Icons.bug_report_outlined),
            ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: () => ref.read(authActionProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: postsAsync.when(
        loading: () => const LoadingIndicator(),
        error: (error, _) {
          final failure = error is FailureException
              ? error.toFailure<List<Post>>()
              : Failure<List<Post>>(
                  message: error.toString(),
                  code: 'UNKNOWN',
                );

          return ErrorStateWidget<List<Post>>(
            failure: failure,
            onRetry: () => ref.invalidate(postsProvider),
          );
        },
        data: (posts) {
          if (posts.isEmpty) {
            return const EmptyStateWidget(
              message: 'No posts yet',
              icon: Icons.article_outlined,
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: posts.length,
            itemExtent: _kPostTileExtent,
            scrollCacheExtent: const ScrollCacheExtent.pixels(500),
            itemBuilder: (context, index) {
              final post = posts[index];
              return DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: Theme.of(context).dividerColor,
                    ),
                  ),
                ),
                child: _PostTile(post: post),
              );
            },
          );
        },
      ),
    );
  }
}

/// Single post row in the list.
class _PostTile extends StatelessWidget {
  /// Creates a post list tile.
  ///
  /// [post] — Post to display.
  const _PostTile({required this.post});

  /// Post shown in this tile.
  final Post post;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListTile(
      title: Text(
        post.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleMedium,
      ),
      subtitle: Text(
        post.body,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall,
      ),
    );
  }
}
