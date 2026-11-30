// Riverpod wiring for the profile feature (Firestore CRUD sample).
//
// currentUserProfileProvider watches the signed-in user's profile in realtime.
// profileActionProvider handles create/update/photo loading without blocking
// the stream.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_result.dart';
import '../../../core/constants/firestore_constants.dart';
import '../../../core/services/image_upload_service.dart';
import '../../auth/providers/auth_provider.dart';
import '../data/i_profile_repository.dart';
import '../data/profile_repository.dart';
import '../models/user_profile.dart';

/// Exposes [IProfileRepository].
final profileRepositoryProvider = Provider<IProfileRepository>((ref) {
  return ProfileRepository();
});

/// Exposes [ImageUploadService] for gallery pick + Storage upload.
final imageUploadServiceProvider = Provider<ImageUploadService>((ref) {
  return ImageUploadService();
});

/// Realtime profile for the currently signed-in user.
///
/// Emits [AsyncData] with [UserProfile], [AsyncError] on failure, or
/// `null` data when logged out. `NOT_FOUND` is exposed as a [FailureException]
/// so the screen can offer create / empty UI.
final currentUserProfileProvider =
    StreamProvider.autoDispose<UserProfile?>((ref) {
  final auth = ref.watch(authStateProvider);

  return auth.when(
    data: (user) {
      if (user == null) {
        return Stream<UserProfile?>.value(null);
      }
      return ref.watch(profileRepositoryProvider).watchProfile(user.uid).map(
        (result) {
          switch (result) {
            case Success(:final data):
              return data;
            case Failure(:final message, :final code):
              throw FailureException(message: message, code: code);
          }
        },
      );
    },
    loading: () => const Stream<UserProfile?>.empty(),
    error: (error, stackTrace) => Stream<UserProfile?>.error(error, stackTrace),
  );
});

/// Form / mutation actions for profile create, update, and photo upload.
final profileActionProvider =
    AsyncNotifierProvider<ProfileActionNotifier, void>(
  ProfileActionNotifier.new,
);

/// Handles profile write operations and photo upload loading state.
class ProfileActionNotifier extends AsyncNotifier<void> {
  /// Idle initial state.
  @override
  Future<void> build() async {}

  /// Creates a default profile for the signed-in user.
  ///
  /// [name] / [bio] — Initial field values.
  /// Returns `true` on success.
  Future<bool> createProfile({
    required String name,
    required String bio,
  }) async {
    final user = ref.read(authStateProvider).asData?.value;
    if (user == null) {
      state = AsyncError(
        const FailureException(
          message: 'You must be signed in.',
          code: 'UNAUTHENTICATED',
        ),
        StackTrace.current,
      );
      return false;
    }

    state = const AsyncLoading();
    final profile = UserProfile(
      uid: user.uid,
      name: name,
      bio: bio,
      createdAt: DateTime.now(),
    );
    final result =
        await ref.read(profileRepositoryProvider).createProfile(profile);
    return _applyVoidResult(result);
  }

  /// Updates name/bio for the signed-in user.
  ///
  /// Returns `true` on success.
  Future<bool> updateProfile({
    required String name,
    required String bio,
  }) async {
    final user = ref.read(authStateProvider).asData?.value;
    if (user == null) {
      state = AsyncError(
        const FailureException(
          message: 'You must be signed in.',
          code: 'UNAUTHENTICATED',
        ),
        StackTrace.current,
      );
      return false;
    }

    state = const AsyncLoading();
    final result = await ref.read(profileRepositoryProvider).updateProfile(
      user.uid,
      {'name': name, 'bio': bio},
    );
    return _applyVoidResult(result);
  }

  /// Picks an image, uploads to Storage, and updates `photoUrl`.
  ///
  /// [context] — Optional; used to show an "Open Settings" dialog when
  /// gallery permission is permanently denied.
  ///
  /// Returns `true` on success; `false` if cancelled or failed.
  Future<bool> updatePhoto({BuildContext? context}) async {
    final user = ref.read(authStateProvider).asData?.value;
    if (user == null) {
      state = AsyncError(
        const FailureException(
          message: 'You must be signed in.',
          code: 'UNAUTHENTICATED',
        ),
        StackTrace.current,
      );
      return false;
    }

    state = const AsyncLoading();
    final upload = await ref.read(imageUploadServiceProvider).pickAndUploadImage(
          storagePath:
              '${FirestoreConstants.profileStoragePath(user.uid)}/avatar.jpg',
          context: context,
        );

    switch (upload) {
      case Failure(:final message, :final code):
        if (code == 'CANCELLED') {
          state = const AsyncData(null);
          return false;
        }
        state = AsyncError(
          FailureException(message: message, code: code),
          StackTrace.current,
        );
        return false;
      case Success(:final data):
        final result = await ref.read(profileRepositoryProvider).updateProfile(
          user.uid,
          {FirestoreConstants.photoUrl: data},
        );
        return _applyVoidResult(result);
    }
  }

  /// Maps a void [Result] into [state] and a boolean.
  bool _applyVoidResult(Result<void> result) {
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
