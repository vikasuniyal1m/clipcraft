// Persists [BrandKit] via [LocalStorage] (Hive).

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../models/brand_kit.dart';

const kBrandKitStorageKey = 'clipcraft_brand_kit_v1';

/// Loads / saves the user brand kit.
final brandKitProvider =
    StateNotifierProvider<BrandKitNotifier, BrandKit>(BrandKitNotifier.new);

/// Brand kit mutations.
class BrandKitNotifier extends StateNotifier<BrandKit> {
  BrandKitNotifier(this._ref) : super(const BrandKit()) {
    _load();
  }

  final Ref _ref;

  void _load() {
    try {
      final raw = _ref.read(localStorageProvider).getString(kBrandKitStorageKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        state = BrandKit.fromJson(decoded);
      } else if (decoded is Map) {
        state = BrandKit.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Keep defaults.
    }
  }

  /// Replaces the kit and persists.
  Future<void> save(BrandKit kit) async {
    state = kit;
    try {
      await _ref
          .read(localStorageProvider)
          .saveString(kBrandKitStorageKey, jsonEncode(kit.toJson()));
    } catch (_) {
      // In-memory state still updates.
    }
  }

  /// Convenience field update.
  Future<void> update({
    String? displayName,
    String? primaryColor,
    String? secondaryColor,
    String? fontFamily,
    String? logoPath,
    bool clearLogo = false,
  }) {
    return save(
      state.copyWith(
        displayName: displayName,
        primaryColor: primaryColor,
        secondaryColor: secondaryColor,
        fontFamily: fontFamily,
        logoPath: logoPath,
        clearLogo: clearLogo,
      ),
    );
  }
}
