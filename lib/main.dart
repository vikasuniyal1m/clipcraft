import 'dart:async';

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
import 'core/constants/firebase_config.dart';
import 'core/providers/core_providers.dart';
import 'core/providers/fcm_providers.dart';
import 'core/router/app_router.dart';
import 'core/services/cache_cleanup_service.dart';
import 'core/services/fcm_service.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/local_storage.dart';
import 'features/auth/providers/auth_provider.dart';
import 'features/settings/providers/settings_provider.dart';
// import 'firebase_options.dart'; // TODO: run `flutterfire configure` to generate this, then uncomment.

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // .env is optional: a missing file must not block runApp (the splash would
  // hang). `isOptional: true` still marks dotenv initialized with an empty map.
  final envReady =
      dotenv.load(fileName: '.env', isOptional: true).catchError((_) {});
  final storage = LocalStorage();
  await Future.wait([envReady, storage.init()]);

  // Prune stale export/temp/preview caches asynchronously without blocking launch.
  unawaited(pruneAppTempCaches());

  final firebaseReady = firebaseEnabled && Firebase.apps.isNotEmpty;
  if (firebaseReady) {
    await FirebaseCrashlytics.instance
        .setCrashlyticsCollectionEnabled(!kDebugMode);
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  final api = ApiService(dioClient: DioClient(localStorage: storage));

  const defSentryDsn = String.fromEnvironment('SENTRY_DSN');
  final envSentryDsn =
      dotenv.isInitialized ? (dotenv.env['SENTRY_DSN']?.trim() ?? '') : '';
  final sentryDsn = defSentryDsn.trim().isNotEmpty
      ? defSentryDsn.trim()
      : envSentryDsn;

  await SentryFlutter.init(
    (options) {
      options.dsn = sentryDsn.isEmpty ? '' : sentryDsn;
      options.environment = kReleaseMode ? 'production' : 'development';
      options.tracesSampleRate = kReleaseMode ? 0.2 : 0.0;
      // Empty DSN disables sending — fine for local clones without Sentry.
    },
    appRunner: () {
      // Report uncaught Flutter and platform errors to Sentry.
      // Chain the handler Sentry installed (it captures + presents), so we
      // don't drop Flutter's own error printing or double-report.
      final previousOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        if (previousOnError != null) {
          previousOnError(details);
        } else {
          FlutterError.presentError(details);
          Sentry.captureException(
            details.exception,
            stackTrace: details.stack,
          );
        }
        if (firebaseEnabled && Firebase.apps.isNotEmpty) {
          FirebaseCrashlytics.instance.recordFlutterFatalError(details);
        }
      };
      PlatformDispatcher.instance.onError = (error, stack) {
        if (firebaseEnabled && Firebase.apps.isNotEmpty) {
          FirebaseCrashlytics.instance.recordError(error, stack, fatal: false);
        }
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
      if (!firebaseEnabled) return;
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
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      scaffoldMessengerKey: messengerKey,
      routerConfig: router,
      // Keep system font scaling from blowing up fixed editor chrome on
      // small phones / accessibility max text size.
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        final clamped = mq.copyWith(
          textScaler: TextScaler.linear(
            mq.textScaler.scale(1).clamp(0.9, 1.3),
          ),
        );
        return MediaQuery(data: clamped, child: child ?? const SizedBox.shrink());
      },
    );
  }
}
