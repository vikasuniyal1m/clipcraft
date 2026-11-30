// Top bar for the InShot-style editor home screen.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/utils/adaptive_layout.dart';

/// Brand title with Pro, Subscribe and Settings shortcuts.
class EditorHomeHeader extends StatelessWidget {
  /// Creates the home header row.
  const EditorHomeHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final textTheme = Theme.of(context).textTheme;
    final iconSize = AdaptiveLayout.s(context, 24);
    final titleStyle = home.brandTitleStyle(textTheme).copyWith(
          fontSize: AdaptiveLayout.s(
            context,
            textTheme.headlineSmall?.fontSize ?? 24,
          ),
        );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AdaptiveLayout.s(context, 4),
        AdaptiveLayout.s(context, 8),
        AdaptiveLayout.s(context, 4),
        0,
      ),
      child: Row(
        children: [
          Text(home.brandTitle, style: titleStyle),
          const Spacer(),
          IconButton(
            tooltip: 'Subscribe',
            iconSize: iconSize,
            onPressed: () => context.push(AppRoutes.subscribe),
            icon: Icon(
              Icons.subscriptions_outlined,
              color: home.brandTextColor,
              size: iconSize,
            ),
          ),
          IconButton(
            tooltip: 'Settings',
            iconSize: iconSize,
            onPressed: () => context.push(AppRoutes.settings),
            icon: Icon(
              Icons.settings,
              color: home.brandTextColor,
              size: iconSize,
            ),
          ),
        ],
      ),
    );
  }
}
