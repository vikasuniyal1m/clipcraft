// Authenticated app shell — bottom nav hidden for now (settings via home header).
//
// Used by [StatefulShellRoute] so tabs keep their navigation state.

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Bottom-nav scaffold wrapping the authenticated feature branches.
class MainShell extends StatelessWidget {
  /// Creates the main shell.
  ///
  /// [navigationShell] — Shell from [StatefulShellRoute.indexedStack].
  const MainShell({
    super.key,
    required this.navigationShell,
  });

  /// Branch navigator host provided by go_router.
  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: navigationShell,
      // TODO: re-enable bottom navigation when Profile tab is needed again.
      // bottomNavigationBar: NavigationBar(
      //   selectedIndex: navigationShell.currentIndex,
      //   onDestinationSelected: (index) {
      //     navigationShell.goBranch(
      //       index,
      //       initialLocation: index == navigationShell.currentIndex,
      //     );
      //   },
      //   destinations: const [
      //     NavigationDestination(
      //       icon: Icon(Icons.video_library_outlined),
      //       selectedIcon: Icon(Icons.video_library),
      //       label: 'Projects',
      //     ),
      //     NavigationDestination(
      //       icon: Icon(Icons.person_outline),
      //       selectedIcon: Icon(Icons.person),
      //       label: 'Profile',
      //     ),
      //   ],
      // ),
    );
  }
}
