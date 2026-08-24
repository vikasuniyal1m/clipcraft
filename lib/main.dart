import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import 'core/api/api_service.dart';
import 'core/api/dio_client.dart';
import 'core/constants/app_constants.dart';
import 'core/providers/core_providers.dart';
import 'core/providers/fcm_providers.dart';
import 'core/router/app_router.dart';
import 'core/services/fcm_service.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/local_storage.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/settings/providers/settings_provider.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: '.env');

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  // Disable Crashlytics collection in debug so local failures don't pollute
  // production crash reports (re-enable in profile/release).
  await FirebaseCrashlytics.instance
      .setCrashlyticsCollectionEnabled(!kDebugMode);

  // Must be registered before [runApp]; top-level handler required by FCM.
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  final storage = LocalStorage();
  await storage.init();

  final api = ApiService(dioClient: DioClient(localStorage: storage));

  final sentryDsn = dotenv.env['SENTRY_DSN']?.trim() ?? '';

  await SentryFlutter.init(
    (options) {
      options.dsn = sentryDsn.isEmpty ? '' : sentryDsn;
      options.environment = kReleaseMode ? 'production' : 'development';
      options.tracesSampleRate = kReleaseMode ? 0.2 : 1.0;
      // Empty DSN disables sending — fine for local clones without Sentry.
    },
    appRunner: () {
      // Report to both Sentry (context/breadcrumbs) and Crashlytics (crashes).
      FlutterError.onError = (details) {
        FirebaseCrashlytics.instance.recordFlutterFatalError(details);
        Sentry.captureException(
          details.exception,
          stackTrace: details.stack,
        );
      };

      PlatformDispatcher.instance.onError = (error, stack) {
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
        Sentry.captureException(error, stackTrace: stack);
        return true;
      };

      runApp(
        ProviderScope(
          overrides: [
            localStorageProvider.overrideWithValue(storage),
            apiServiceProvider.overrideWithValue(api),
          ],
          child: const MyApp(),
        ),
      );
    },
  );
}

/// Root application widget using [MaterialApp.router].
class MyApp extends ConsumerWidget {
  /// Creates the root app.
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(goRouterProvider);
    final messengerKey = ref.watch(scaffoldMessengerKeyProvider);
    final themeMode = ref.watch(themeModeProvider);

    // Initialize / tear down FCM when auth state settles on a user.
    ref.listen(authStateProvider, (previous, next) {
      next.when(
        data: (user) {
          final fcm = ref.read(fcmServiceProvider);
          if (user != null) {
            fcm.initializeForUser(user.uid);
          } else {
            fcm.disposeHandlers();
          }
        },
        loading: () {},
        error: (error, stackTrace) {},
      );
    });

    return MaterialApp.router(
      title: AppConstants.appName,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      scaffoldMessengerKey: messengerKey,
      routerConfig: router,
    );
  }
}
