// Shared Riverpod providers for core dependencies (storage + API).
//
// Override these in [ProviderScope] from `main.dart` after dotenv / Hive init.
// Feature repositories should watch [apiServiceProvider], not create Dio themselves.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_service.dart';
import '../api/dio_client.dart';
import '../constants/firebase_config.dart';
import '../services/analytics_service.dart';
import '../services/permission_service.dart';
import '../utils/local_storage.dart';

/// Provides the app-wide [LocalStorage] instance.
///
/// Must be overridden in `main` after `LocalStorage.init()` completes.
final localStorageProvider = Provider<LocalStorage>((ref) {
  throw UnimplementedError(
    'localStorageProvider must be overridden in ProviderScope after LocalStorage.init().',
  );
});

/// Provides the shared [ApiService] used by feature repositories.
///
/// Must be overridden in `main` after dotenv load and storage init.
final apiServiceProvider = Provider<ApiService>((ref) {
  throw UnimplementedError(
    'apiServiceProvider must be overridden in ProviderScope after ApiService is created.',
  );
});

/// Shared [AnalyticsService] wrapping Firebase Analytics.
final analyticsServiceProvider = Provider<AnalyticsService>((ref) {
  return AnalyticsService(enabled: firebaseEnabled);
});

/// Shared [PermissionService] for camera / gallery / notifications.
final permissionServiceProvider = Provider<PermissionService>((ref) {
  return const PermissionService();
});

/// Builds a default [ApiService] from [localStorageProvider].
///
/// Prefer overriding [apiServiceProvider] directly in `main` so construction
/// happens once next to dotenv / Hive setup. This helper is available when you
/// only override [localStorageProvider].
ApiService createApiService(LocalStorage storage) {
  return ApiService(dioClient: DioClient(localStorage: storage));
}
