// Auth data layer — wraps Firebase Auth and returns core [Result] types.
//
// On successful sign-in / sign-up / OTP verify, persists the ID token under
// [LocalStorage.authTokenKey] so [DioClient] can attach it to API calls.

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/api/api_result.dart';
import '../../../core/utils/local_storage.dart';
import '../models/app_user.dart';
import 'i_auth_repository.dart';

/// Firebase Auth repository for email/password and phone OTP.
///
/// Never throws to callers — all public async methods return [Result].
class AuthRepository implements IAuthRepository {
  /// Creates an [AuthRepository].
  ///
  /// [localStorage] — Used to persist / clear the auth ID token.
  /// [firebaseAuth] — Optional override for tests; defaults to [FirebaseAuth.instance].
  AuthRepository({
    required this.localStorage,
    FirebaseAuth? firebaseAuth,
  }) : _auth = firebaseAuth ?? FirebaseAuth.instance;

  /// Local storage used for the API auth token.
  final LocalStorage localStorage;

  final FirebaseAuth _auth;

  /// Emits the current [AppUser] whenever Firebase auth state changes.
  ///
  /// `null` means signed out. Also syncs the ID token in [LocalStorage].
  @override
  Stream<AppUser?> authStateChanges() {
    return _auth.authStateChanges().asyncMap((user) async {
      if (user == null) {
        await localStorage.delete(LocalStorage.authTokenKey);
        return null;
      }
      await _persistIdToken(user);
      return _mapUser(user);
    });
  }

  /// Returns the currently signed-in user, or `null` if logged out.
  ///
  /// Synchronous snapshot of [FirebaseAuth.currentUser] — does not refresh tokens.
  @override
  AppUser? getCurrentUser() {
    final user = _auth.currentUser;
    if (user == null) return null;
    return _mapUser(user);
  }

  /// Registers a new user with [email] and [password].
  ///
  /// Returns [Success] with [AppUser] on success, or [Failure] with a
  /// user-facing message on error.
  @override
  Future<Result<AppUser>> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        return const Failure(
          message: 'Sign up failed. Please try again.',
          code: 'SIGN_UP_FAILED',
        );
      }
      await _persistIdToken(user);
      return Success(_mapUser(user));
    } on FirebaseAuthException catch (error) {
      return Failure(
        message: _mapFirebaseMessage(error),
        code: error.code,
      );
    } catch (_) {
      return const Failure(
        message: 'Something went wrong. Please try again.',
        code: 'UNKNOWN',
      );
    }
  }

  /// Signs in an existing user with [email] and [password].
  ///
  /// Returns [Success] with [AppUser] on success, or [Failure] on error.
  @override
  Future<Result<AppUser>> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        return const Failure(
          message: 'Sign in failed. Please try again.',
          code: 'SIGN_IN_FAILED',
        );
      }
      await _persistIdToken(user);
      return Success(_mapUser(user));
    } on FirebaseAuthException catch (error) {
      return Failure(
        message: _mapFirebaseMessage(error),
        code: error.code,
      );
    } catch (_) {
      return const Failure(
        message: 'Something went wrong. Please try again.',
        code: 'UNKNOWN',
      );
    }
  }

  /// Sends an SMS OTP to [phoneNumber] (E.164 format, e.g. `+15555550123`).
  ///
  /// Returns [Success] with the Firebase `verificationId` needed by [verifyOtp],
  /// or [Failure] if sending fails.
  @override
  Future<Result<String>> sendOtp(String phoneNumber) async {
    final completer = Completer<Result<String>>();

    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phoneNumber.trim(),
        verificationCompleted: (credential) async {
          // Android auto-retrieval — sign in immediately when possible.
          try {
            final result = await _auth.signInWithCredential(credential);
            final user = result.user;
            if (user != null) {
              await _persistIdToken(user);
            }
            if (!completer.isCompleted) {
              // Sentinel: user is already signed in; no manual code needed.
              completer.complete(const Success('__auto_verified__'));
            }
          } catch (_) {
            if (!completer.isCompleted) {
              completer.complete(
                const Failure(
                  message:
                      'Automatic verification failed. Enter the code manually.',
                  code: 'AUTO_VERIFY_FAILED',
                ),
              );
            }
          }
        },
        verificationFailed: (error) {
          if (!completer.isCompleted) {
            completer.complete(
              Failure(
                message: _mapFirebaseMessage(error),
                code: error.code,
              ),
            );
          }
        },
        codeSent: (verificationId, _) {
          if (!completer.isCompleted) {
            completer.complete(Success(verificationId));
          }
        },
        codeAutoRetrievalTimeout: (verificationId) {
          if (!completer.isCompleted) {
            completer.complete(Success(verificationId));
          }
        },
      );
    } on FirebaseAuthException catch (error) {
      return Failure(
        message: _mapFirebaseMessage(error),
        code: error.code,
      );
    } catch (_) {
      return const Failure(
        message: 'Could not send verification code. Please try again.',
        code: 'OTP_SEND_FAILED',
      );
    }

    return completer.future;
  }

  /// Verifies the SMS [smsCode] for a prior [verificationId] from [sendOtp].
  ///
  /// Returns [Success] with [AppUser] on success, or [Failure] on error.
  @override
  Future<Result<AppUser>> verifyOtp({
    required String verificationId,
    required String smsCode,
  }) async {
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: smsCode.trim(),
      );
      final result = await _auth.signInWithCredential(credential);
      final user = result.user;
      if (user == null) {
        return const Failure(
          message: 'OTP verification failed. Please try again.',
          code: 'OTP_VERIFY_FAILED',
        );
      }
      await _persistIdToken(user);
      return Success(_mapUser(user));
    } on FirebaseAuthException catch (error) {
      return Failure(
        message: _mapFirebaseMessage(error),
        code: error.code,
      );
    } catch (_) {
      return const Failure(
        message: 'Something went wrong. Please try again.',
        code: 'UNKNOWN',
      );
    }
  }

  /// Signs the current user out and clears the stored auth token.
  ///
  /// Returns [Success] with `null` data via [Result] void-style success,
  /// or [Failure] if sign-out fails.
  @override
  Future<Result<void>> signOut() async {
    try {
      await _auth.signOut();
      await localStorage.delete(LocalStorage.authTokenKey);
      return const Success<void>(null);
    } on FirebaseAuthException catch (error) {
      return Failure(
        message: _mapFirebaseMessage(error),
        code: error.code,
      );
    } catch (_) {
      return const Failure(
        message: 'Could not sign out. Please try again.',
        code: 'SIGN_OUT_FAILED',
      );
    }
  }

  /// Maps a Firebase [User] to [AppUser].
  AppUser _mapUser(User user) {
    return AppUser(
      uid: user.uid,
      email: user.email,
      phone: user.phoneNumber,
      displayName: user.displayName,
    );
  }

  /// Saves the Firebase ID token for Dio's auth interceptor.
  Future<void> _persistIdToken(User user) async {
    // A failed refresh (e.g. offline) must not error the auth stream, or the
    // router treats the user as signed out.
    try {
      final token = await user.getIdToken();
      if (token != null && token.isNotEmpty) {
        await localStorage.saveString(LocalStorage.authTokenKey, token);
      }
    } catch (_) {}
  }

  /// Converts [FirebaseAuthException] codes into user-facing messages.
  String _mapFirebaseMessage(FirebaseAuthException error) {
    switch (error.code) {
      case 'email-already-in-use':
        return 'An account already exists for that email.';
      case 'invalid-email':
        return 'Please enter a valid email address.';
      case 'weak-password':
        return 'Password is too weak. Use at least 6 characters.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Invalid email or password.';
      case 'user-disabled':
        return 'This account has been disabled.';
      case 'too-many-requests':
        return 'Too many attempts. Please try again later.';
      case 'invalid-phone-number':
        return 'Please enter a valid phone number with country code.';
      case 'invalid-verification-code':
        return 'Invalid verification code. Please try again.';
      case 'session-expired':
        return 'The verification session expired. Request a new code.';
      default:
        return error.message ?? 'Authentication failed. Please try again.';
    }
  }
}
