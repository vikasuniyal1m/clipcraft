// Theme mode + notification preference providers backed by [LocalStorage].

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/utils/local_storage.dart';

/// Persisted [ThemeMode] (`light` / `dark` / `system`).
final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  return ThemeModeNotifier(ref.watch(localStorageProvider));
});

/// Whether the user wants push notifications (in-app preference).
final notificationsEnabledProvider =
    StateNotifierProvider<NotificationsEnabledNotifier, bool>((ref) {
  return NotificationsEnabledNotifier(ref.watch(localStorageProvider));
});

/// Loads / saves [ThemeMode] via Hive [LocalStorage].
class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  /// Creates a notifier and hydrates from storage.
  ThemeModeNotifier(this._storage) : super(_read(_storage));

  final LocalStorage _storage;

  static ThemeMode _read(LocalStorage storage) {
    switch (storage.getString(LocalStorage.themeModeKey)) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  /// Sets and persists [mode].
  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await _storage.saveString(LocalStorage.themeModeKey, value);
  }

  /// Cycles light → dark → system → light (used by a simple settings toggle).
  Future<void> cycle() async {
    final next = switch (state) {
      ThemeMode.light => ThemeMode.dark,
      ThemeMode.dark => ThemeMode.system,
      ThemeMode.system => ThemeMode.light,
    };
    await setThemeMode(next);
  }
}

/// Loads / saves the notifications enabled flag.
class NotificationsEnabledNotifier extends StateNotifier<bool> {
  /// Creates a notifier; defaults to `true` when unset.
  NotificationsEnabledNotifier(this._storage)
      : super(_storage.getString(LocalStorage.notificationsEnabledKey) != 'false');

  final LocalStorage _storage;

  /// Updates the preference and persists it.
  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    await _storage.saveString(
      LocalStorage.notificationsEnabledKey,
      enabled ? 'true' : 'false',
    );
  }
}
