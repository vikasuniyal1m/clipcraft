// Top bar for the InShot-style editor home screen.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/editor_home_theme.dart';

/// Brand title with Pro, Subscribe and Settings shortcuts.
class EditorHomeHeader extends StatelessWidget {
  /// Creates the home header row.
  const EditorHomeHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final textTheme = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
      child: Row(
        children: [
          Text(home.brandTitle, style: home.brandTitleStyle(textTheme)),
          const Spacer(),
          IconButton(
            tooltip: 'Subscribe',
            onPressed: () => context.push(AppRoutes.subscribe),
            icon: Icon(
              Icons.subscriptions_outlined,
              color: home.brandTextColor,
            ),
          ),
          IconButton(
            tooltip: 'Pro',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Pro features coming soon')),
              );
            },
            icon: Icon(
              Icons.workspace_premium,
              color: home.proIconColor,
            ),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.push(AppRoutes.settings),
            icon: Icon(Icons.settings, color: home.brandTextColor),
          ),
        ],
      ),
    );
  }
}
