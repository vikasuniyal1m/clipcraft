// Thin Hive wrapper for simple key-value local persistence.
//
// Provides typed helpers for strings and maps so feature layers do not
// depend on Hive APIs directly. Call [LocalStorage.init] once at app startup
// before reading or writing values.

import 'package:hive_flutter/hive_flutter.dart';

/// Local key-value storage backed by a single Hive box.
///
/// All methods are synchronous after [init] completes, except [init] itself.
class LocalStorage {
  /// Hive box name used for app-wide key-value storage.
  static const String boxName = 'app_storage';

  /// Default key used to persist the auth token for API requests.
  static const String authTokenKey = 'auth_token';

  /// Theme mode: `light` | `dark` | `system` (default when missing).
  static const String themeModeKey = 'theme_mode';

  /// In-app notifications preference: `true` | `false` (default enabled).
  static const String notificationsEnabledKey = 'notifications_enabled';

  Box<dynamic>? _box;

  /// Whether Hive has been initialized and the storage box is open.
  bool get isInitialized => _box != null && _box!.isOpen;

  /// Initializes Hive for Flutter and opens the app storage box.
  ///
  /// Must be awaited once during app startup (e.g. in `main`) before any
  /// other [LocalStorage] methods are called.
  ///
  /// Returns a [Future] that completes when the box is ready.
  Future<void> init() async {
    await Hive.initFlutter();
    _box = await Hive.openBox<dynamic>(boxName);
  }

  /// Persists a string [value] under [key].
  ///
  /// [key] — Unique storage key.
  /// [value] — String value to store.
  Future<void> saveString(String key, String value) async {
    await _requireBox().put(key, value);
  }

  /// Reads a string previously stored under [key].
  ///
  /// [key] — Unique storage key.
  ///
  /// Returns the stored string, or `null` if the key is missing or not a string.
  String? getString(String key) {
    final value = _requireBox().get(key);
    return value is String ? value : null;
  }

  /// Persists a [Map] under [key] (useful for simple JSON-like objects).
  ///
  /// [key] — Unique storage key.
  /// [value] — Map of primitive / Hive-compatible values.
  Future<void> saveObject(String key, Map<String, dynamic> value) async {
    await _requireBox().put(key, value);
  }

  /// Reads a map previously stored under [key].
  ///
  /// [key] — Unique storage key.
  ///
  /// Returns a `Map<String, dynamic>`, or `null` if missing or not a map.
  Map<String, dynamic>? getObject(String key) {
    final value = _requireBox().get(key);
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    return null;
  }

  /// Removes the value stored under [key], if any.
  ///
  /// [key] — Unique storage key to delete.
  Future<void> delete(String key) async {
    await _requireBox().delete(key);
  }

  /// Clears all keys from the storage box.
  ///
  /// Use with care — this removes every persisted entry, including auth tokens.
  Future<void> clear() async {
    await _requireBox().clear();
  }

  /// Returns the open Hive box, or throws if [init] has not been called.
  Box<dynamic> _requireBox() {
    final box = _box;
    if (box == null || !box.isOpen) {
      throw StateError(
        'LocalStorage has not been initialized. Call LocalStorage.init() first.',
      );
    }
    return box;
  }
}
