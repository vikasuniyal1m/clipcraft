// Shared FCM + ScaffoldMessenger providers for push notification UX.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/profile/providers/profile_provider.dart';
import '../providers/core_providers.dart';
import '../services/fcm_service.dart';

/// Global [ScaffoldMessenger] key for foreground FCM SnackBars.
final scaffoldMessengerKeyProvider =
    Provider<GlobalKey<ScaffoldMessengerState>>((ref) {
  return GlobalKey<ScaffoldMessengerState>();
});

/// App-wide [FcmService] wired to profile token persistence.
final fcmServiceProvider = Provider<FcmService>((ref) {
  return FcmService(
    profileRepository: ref.watch(profileRepositoryProvider),
    localStorage: ref.watch(localStorageProvider),
    messengerKey: ref.watch(scaffoldMessengerKeyProvider),
  );
});
