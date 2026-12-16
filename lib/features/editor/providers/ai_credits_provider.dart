// Free daily AI credits + Pro entitlement (local Hive).

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';

const _kCreditsKey = 'clipcraft_ai_credits_v1';
const _kCreditsDayKey = 'clipcraft_ai_credits_day_v1';
const _kProKey = 'clipcraft_pro_unlocked_v1';

/// Default free AI actions per UTC day.
const kDailyAiCredits = 8;

/// Snapshot of credit / pro state.
class AiCreditsState {
  const AiCreditsState({
    required this.remaining,
    required this.isPro,
    required this.dayKey,
  });

  final int remaining;
  final bool isPro;
  final String dayKey;

  bool get canUseAi => isPro || remaining > 0;
}

/// Loads / spends daily AI credits.
final aiCreditsProvider =
    StateNotifierProvider<AiCreditsNotifier, AiCreditsState>(
  AiCreditsNotifier.new,
);

/// Credit mutations.
class AiCreditsNotifier extends StateNotifier<AiCreditsState> {
  AiCreditsNotifier(this._ref)
      : super(
          AiCreditsState(
            remaining: kDailyAiCredits,
            isPro: false,
            dayKey: _utcDay(),
          ),
        ) {
    _load();
  }

  final Ref _ref;

  static String _utcDay() {
    final n = DateTime.now().toUtc();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-'
        '${n.day.toString().padLeft(2, '0')}';
  }

  void _load() {
    try {
      final storage = _ref.read(localStorageProvider);
      final day = storage.getString(_kCreditsDayKey) ?? _utcDay();
      final today = _utcDay();
      final isPro = storage.getString(_kProKey) == '1';
      if (day != today) {
        state = AiCreditsState(
          remaining: kDailyAiCredits,
          isPro: isPro,
          dayKey: today,
        );
        _persist();
        return;
      }
      final raw = storage.getString(_kCreditsKey);
      final remaining = int.tryParse(raw ?? '') ?? kDailyAiCredits;
      state = AiCreditsState(
        remaining: remaining.clamp(0, kDailyAiCredits),
        isPro: isPro,
        dayKey: today,
      );
    } catch (_) {
      // Keep defaults.
    }
  }

  Future<void> _persist() async {
    try {
      final storage = _ref.read(localStorageProvider);
      await storage.saveString(_kCreditsDayKey, state.dayKey);
      await storage.saveString(_kCreditsKey, '${state.remaining}');
      await storage.saveString(_kProKey, state.isPro ? '1' : '0');
    } catch (_) {}
  }

  /// Spends one credit unless Pro. Returns false when blocked.
  Future<bool> consume() async {
    _load();
    if (state.isPro) return true;
    if (state.remaining <= 0) return false;
    state = AiCreditsState(
      remaining: state.remaining - 1,
      isPro: state.isPro,
      dayKey: state.dayKey,
    );
    await _persist();
    return true;
  }

  /// Dev / settings toggle for Pro tier.
  Future<void> setPro(bool value) async {
    state = AiCreditsState(
      remaining: state.remaining,
      isPro: value,
      dayKey: state.dayKey,
    );
    await _persist();
  }

  /// Resets the daily free bucket.
  Future<void> resetDaily() async {
    state = AiCreditsState(
      remaining: kDailyAiCredits,
      isPro: state.isPro,
      dayKey: _utcDay(),
    );
    await _persist();
  }
}
