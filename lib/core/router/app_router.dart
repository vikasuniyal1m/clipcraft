// App navigation with go_router + auth-aware redirects.
//
// Logged-out users are sent to /login; logged-in users hitting auth routes
// are sent to /projects. Authenticated tabs (Projects, Profile, Settings)
// live under a shell with bottom navigation.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/providers/auth_provider.dart';
import '../constants/firebase_config.dart';
import '../../features/auth/screens/login_screen.dart';
import '../../features/auth/screens/otp_screen.dart';
import '../../features/auth/screens/signup_screen.dart';
import '../../features/editor/screens/editor_screen.dart';
import '../../features/collage/models/collage_mode.dart';
import '../../features/collage/screens/collage_editor_screen.dart';
import '../../features/collage/screens/collage_gallery_screen.dart';
import '../../features/media_gallery/screens/video_media_gallery_screen.dart';
import '../../features/photo/screens/photo_editor_screen.dart';
import '../../features/profile/screens/profile_screen.dart';
import '../../features/projects/screens/projects_screen.dart';
import '../../features/settings/screens/settings_screen.dart';
import '../../features/subscribe/screens/subscribe_screen.dart';
import 'main_shell.dart';

/// Route path constants used across the app.
abstract final class AppRoutes {
  /// Email/password login.
  static const login = '/login';

  /// Email/password registration.
  static const signup = '/signup';

  /// Phone OTP sign-in.
  static const otp = '/otp';

  /// Saved editor projects (main tab).
  static const projects = '/projects';

  /// Full-screen video editor — use [editorPath].
  static const editor = '/editor';

  /// Current user's Firestore profile (protected).
  static const profile = '/profile';

  /// App settings (theme, notifications, sign-out) — protected.
  static const settings = '/settings';

  /// Full-screen album / material picker for new videos.
  static const videoMediaGallery = '/video-media-gallery';

  /// Full-screen single-image photo editor.
  static const photoEditor = '/photo-editor';

  /// Full-screen collage editor.
  static const collageEditor = '/collage-editor';

  /// Full-screen Gallery/Layout/Border picker shown before the Grid
  /// collage editor opens.
  static const collageGallery = '/collage-gallery';

  /// Subscribe feed screen.
  static const subscribe = '/subscribe';

  /// Builds `/editor/:projectId`.
  static String editorPath(String projectId) => '$editor/$projectId';

  /// Paths that do not require an authenticated user.
  static const authPaths = <String>{login, signup, otp};

  /// Authenticated destinations (documented for clarity; redirect protects
  /// every path that is not in [authPaths]).
  static const protectedPaths = <String>{
    projects,
    profile,
    settings,
    editor,
    videoMediaGallery,
    photoEditor,
    collageEditor,
    collageGallery,
    subscribe,
  };
}

/// Notifies [GoRouter] when auth state changes so [redirect] re-evaluates.
class GoRouterRefreshNotifier extends ChangeNotifier {
  /// Triggers a router refresh.
  void refresh() => notifyListeners();
}

/// Provides a [GoRouterRefreshNotifier] linked to [authStateProvider].
final goRouterRefreshProvider = Provider<GoRouterRefreshNotifier>((ref) {
  final notifier = GoRouterRefreshNotifier();
  ref.listen(authStateProvider, (previous, next) => notifier.refresh());
  ref.onDispose(notifier.dispose);
  return notifier;
});

/// Root navigator key — full-screen routes (settings, editor, gallery) push here
/// so they sit above the [StatefulShellRoute] and can pop back.
final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// Temporary guest-mode flag for App Review submission.
/// Keep this disabled while the app is being reviewed as a no-login build.
/// Flip back to `true` when auth is fully restored.
/// Login is only ever enforced when Firebase is enabled; otherwise every
/// sign-in would fail with FIREBASE_DISABLED and lock users out.
const _kRequireLoginFlag = false;
const _kRequireLogin = _kRequireLoginFlag && firebaseEnabled;

/// App-wide [GoRouter] with auth redirects and a tabbed shell.
final goRouterProvider = Provider<GoRouter>((ref) {
  final refresh = ref.watch(goRouterRefreshProvider);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: AppRoutes.projects,
    refreshListenable: refresh,
    debugLogDiagnostics: kDebugMode,
    redirect: (context, state) {
      if (!_kRequireLogin) return null;
      final authAsync = ref.read(authStateProvider);

      if (authAsync.isLoading) return null;

      final loggedIn = authAsync.asData?.value != null;
      final location = state.matchedLocation;
      final onAuthRoute = AppRoutes.authPaths.contains(location);

      if (!loggedIn && !onAuthRoute) {
        return AppRoutes.login;
      }
      if (loggedIn && onAuthRoute) {
        return AppRoutes.projects;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.login,
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.signup,
        name: 'signup',
        builder: (context, state) => const SignupScreen(),
      ),
      GoRoute(
        path: AppRoutes.otp,
        name: 'otp',
        builder: (context, state) => const OtpScreen(),
      ),
      GoRoute(
        path: AppRoutes.videoMediaGallery,
        name: 'videoMediaGallery',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const VideoMediaGalleryScreen(),
      ),
      GoRoute(
        path: '${AppRoutes.editor}/:projectId',
        name: 'editor',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) {
          final projectId = state.pathParameters['projectId']!;
          return EditorScreen(projectId: projectId);
        },
      ),
      GoRoute(
        path: AppRoutes.photoEditor,
        name: 'photoEditor',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const PhotoEditorScreen(),
      ),
      GoRoute(
        path: AppRoutes.collageGallery,
        name: 'collageGallery',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const CollageGalleryScreen(),
      ),
      GoRoute(
        path: AppRoutes.collageEditor,
        name: 'collageEditor',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => CollageEditorScreen(
          initialMode: state.extra is CollageMode
              ? state.extra! as CollageMode
              : CollageMode.grid,
        ),
      ),
      GoRoute(
        path: AppRoutes.settings,
        name: 'settings',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.subscribe,
        name: 'subscribe',
        parentNavigatorKey: rootNavigatorKey,
        builder: (context, state) => const SubscribeScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.projects,
                name: 'projects',
                builder: (context, state) => const ProjectsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                name: 'profile',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
