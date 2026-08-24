// Riverpod providers for auth state and form submission actions.
//
// [authStateProvider] tracks the signed-in user (null = logged out).
// [authActionProvider] handles login/signup/OTP loading + errors separately
// so form spinners never block the auth-state stream used by the router.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_result.dart';
import '../../../core/providers/core_providers.dart';
import '../data/auth_repository.dart';
import '../data/i_auth_repository.dart';
import '../models/app_user.dart';

/// Exposes [IAuthRepository] using shared [localStorageProvider].
final authRepositoryProvider = Provider<IAuthRepository>((ref) {
  return AuthRepository(localStorage: ref.watch(localStorageProvider));
});

/// Streams the current [AppUser], or `null` when signed out.
///
/// Driven by [FirebaseAuth.authStateChanges] via [AuthRepository].
/// The router watches this to redirect between auth and home routes.
final authStateProvider = StreamProvider<AppUser?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges();
});

/// Handles auth form submissions (loading / error) without touching
/// [authStateProvider].
///
/// Screens call [AuthActionNotifier.signInWithEmail], etc., and watch
/// `ref.watch(authActionProvider)` for spinner / inline error UI.
final authActionProvider =
    AsyncNotifierProvider<AuthActionNotifier, void>(AuthActionNotifier.new);

/// Form-action notifier for email auth and phone OTP flows.
class AuthActionNotifier extends AsyncNotifier<void> {
  /// Last OTP [verificationId] from a successful [sendOtp] call.
  String? verificationId;

  /// Idle initial state — no in-flight form action.
  @override
  Future<void> build() async {}

  /// Clears error/loading so the form can be reused.
  void reset() {
    verificationId = null;
    state = const AsyncData(null);
  }

  /// Signs in with email/password; sets [state] to loading then data/error.
  ///
  /// Returns `true` on [Success], `false` on [Failure].
  Future<bool> signInWithEmail({
    required String email,
    required String password,
  }) async {
    state = const AsyncLoading();
    final result = await ref.read(authRepositoryProvider).signInWithEmail(
          email: email,
          password: password,
        );
    return _applyResult(result);
  }

  /// Registers with email/password; sets [state] to loading then data/error.
  ///
  /// Returns `true` on [Success], `false` on [Failure].
  Future<bool> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    state = const AsyncLoading();
    final result = await ref.read(authRepositoryProvider).signUpWithEmail(
          email: email,
          password: password,
        );
    return _applyResult(result);
  }

  /// Sends an OTP and stores [verificationId] on success.
  ///
  /// Returns `true` when a verification id was received.
  Future<bool> sendOtp(String phoneNumber) async {
    state = const AsyncLoading();
    final result =
        await ref.read(authRepositoryProvider).sendOtp(phoneNumber);

    switch (result) {
      case Success(:final data):
        if (data != '__auto_verified__') {
          verificationId = data;
        }
        state = const AsyncData(null);
        return true;
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
    }
  }

  /// Verifies the SMS code using the stored [verificationId].
  ///
  /// Returns `true` on [Success], `false` on [Failure].
  Future<bool> verifyOtp(String smsCode) async {
    final id = verificationId;
    if (id == null || id.isEmpty) {
      state = AsyncError(
        const FailureException(
          message: 'Request a verification code first.',
          code: 'MISSING_VERIFICATION_ID',
        ),
        StackTrace.current,
      );
      return false;
    }

    state = const AsyncLoading();
    final result = await ref.read(authRepositoryProvider).verifyOtp(
          verificationId: id,
          smsCode: smsCode,
        );
    return _applyResult(result);
  }

  /// Signs out the current user.
  ///
  /// Returns `true` on success.
  Future<bool> signOut() async {
    state = const AsyncLoading();
    final result = await ref.read(authRepositoryProvider).signOut();
    switch (result) {
      case Success():
        verificationId = null;
        state = const AsyncData(null);
        return true;
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
    }
  }

  /// Maps a [Result] into [state] and a boolean success flag.
  bool _applyResult(Result<AppUser> result) {
    switch (result) {
      case Success():
        state = const AsyncData(null);
        return true;
      case Failure(:final message, :final code):
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
    }
  }
}
