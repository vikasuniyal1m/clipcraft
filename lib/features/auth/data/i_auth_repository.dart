// Abstract auth repository contract (Dependency Inversion).

import '../../../core/api/api_result.dart';
import '../models/app_user.dart';

/// Contract for authentication and session operations.
abstract class IAuthRepository {
  /// Emits the current user whenever auth state changes (`null` = signed out).
  Stream<AppUser?> authStateChanges();

  /// Synchronous snapshot of the current user, or `null`.
  AppUser? getCurrentUser();

  /// Registers with email/password.
  Future<Result<AppUser>> signUpWithEmail({
    required String email,
    required String password,
  });

  /// Signs in with email/password.
  Future<Result<AppUser>> signInWithEmail({
    required String email,
    required String password,
  });

  /// Sends an OTP and returns the verification id on success.
  Future<Result<String>> sendOtp(String phoneNumber);

  /// Verifies an SMS OTP.
  Future<Result<AppUser>> verifyOtp({
    required String verificationId,
    required String smsCode,
  });

  /// Signs out and clears the stored auth token.
  Future<Result<void>> signOut();
}
