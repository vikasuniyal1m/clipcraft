// Profile data layer — Firestore CRUD returning core [Result] types.
//
// Collection name: `profiles` (lowercase plural). Document id = auth uid.

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/api/api_result.dart';
import '../../../core/constants/firestore_constants.dart';
import '../models/user_profile.dart';
import 'i_profile_repository.dart';

/// Firestore repository for user profiles.
///
/// Soft-deletes set `isDeleted: true` instead of removing the document.
/// Hard [deleteProfile] is available when a true remove is required.
class ProfileRepository implements IProfileRepository {
  /// Creates a [ProfileRepository].
  ///
  /// [firestore] — Optional override for tests; defaults to [FirebaseFirestore.instance].
  ProfileRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _profiles =>
      _firestore.collection(FirestoreConstants.profiles);

  /// Creates a new profile document for [profile.uid].
  ///
  /// Sets [UserProfile.createdAt] / writes Firestore [Timestamp] fields.
  /// Returns [Failure] if the write fails.
  @override
  Future<Result<void>> createProfile(UserProfile profile) async {
    try {
      final data = profile.toFirestore();
      data[FirestoreConstants.createdAt] = FieldValue.serverTimestamp();
      data[FirestoreConstants.updatedAt] = FieldValue.serverTimestamp();
      data[FirestoreConstants.isDeleted] = false;
      await _profiles.doc(profile.uid).set(data);
      return const Success<void>(null);
    } on FirebaseException catch (error) {
      return Failure(
        message: error.message ?? 'Could not create profile.',
        code: error.code,
      );
    } catch (_) {
      return const Failure(
        message: 'Could not create profile. Please try again.',
        code: 'PROFILE_CREATE_FAILED',
      );
    }
  }

  /// Reads a single profile by [uid].
  ///
  /// Returns [Failure] with code `NOT_FOUND` when missing or soft-deleted.
  @override
  Future<Result<UserProfile>> getProfile(String uid) async {
    try {
      final snap = await _profiles.doc(uid).get();
      if (!snap.exists || snap.data() == null) {
        return const Failure(
          message: 'Profile not found.',
          code: 'NOT_FOUND',
        );
      }
      final profile = UserProfile.fromFirestore(snap);
      if (profile.isDeleted) {
        return const Failure(
          message: 'Profile not found.',
          code: 'NOT_FOUND',
        );
      }
      return Success(profile);
    } on FirebaseException catch (error) {
      return Failure(
        message: error.message ?? 'Could not load profile.',
        code: error.code,
      );
    } catch (_) {
      return const Failure(
        message: 'Could not load profile. Please try again.',
        code: 'PROFILE_GET_FAILED',
      );
    }
  }

  /// Partially updates the profile document for [uid].
  ///
  /// [data] — Fields to merge (e.g. `{'name': 'Ada', 'bio': '...'}`).
  /// Always sets `updatedAt` to a server timestamp.
  /// If the document is missing, writes a stub that satisfies create
  /// rules (`uid`, `name`, `bio`, `createdAt`, `isDeleted`).
  @override
  Future<Result<void>> updateProfile(
    String uid,
    Map<String, dynamic> data,
  ) async {
    try {
      final payload = Map<String, dynamic>.from(data)
        ..[FirestoreConstants.updatedAt] = FieldValue.serverTimestamp();
      final doc = _profiles.doc(uid);
      final existing = await doc.get();
      if (existing.exists) {
        await doc.set(payload, SetOptions(merge: true));
      } else {
        await doc.set({
          'uid': uid,
          'name': '',
          'bio': '',
          FirestoreConstants.createdAt: FieldValue.serverTimestamp(),
          FirestoreConstants.isDeleted: false,
          ...payload,
        });
      }
      return const Success<void>(null);
    } on FirebaseException catch (error) {
      return Failure(
        message: error.message ?? 'Could not update profile.',
        code: error.code,
      );
    } catch (_) {
      return const Failure(
        message: 'Could not update profile. Please try again.',
        code: 'PROFILE_UPDATE_FAILED',
      );
    }
  }

  /// Soft-deletes the profile by setting `isDeleted: true`.
  ///
  /// Prefer this over removing the document so history can be retained.
  @override
  Future<Result<void>> deleteProfile(String uid) async {
    try {
      await _profiles.doc(uid).update({
        FirestoreConstants.isDeleted: true,
        FirestoreConstants.updatedAt: FieldValue.serverTimestamp(),
      });
      return const Success<void>(null);
    } on FirebaseException catch (error) {
      return Failure(
        message: error.message ?? 'Could not delete profile.',
        code: error.code,
      );
    } catch (_) {
      return const Failure(
        message: 'Could not delete profile. Please try again.',
        code: 'PROFILE_DELETE_FAILED',
      );
    }
  }

  /// Watches the profile document for [uid] in realtime.
  ///
  /// Emits [Success] on each snapshot, or [Failure] when missing / deleted /
  /// an error occurs. Soft-deleted docs emit `NOT_FOUND`.
  @override
  Stream<Result<UserProfile>> watchProfile(String uid) async* {
    try {
      await for (final snap in _profiles.doc(uid).snapshots()) {
        if (!snap.exists || snap.data() == null) {
          yield const Failure<UserProfile>(
            message: 'Profile not found.',
            code: 'NOT_FOUND',
          );
          continue;
        }
        try {
          final profile = UserProfile.fromFirestore(snap);
          if (profile.isDeleted) {
            yield const Failure<UserProfile>(
              message: 'Profile not found.',
              code: 'NOT_FOUND',
            );
          } else {
            yield Success(profile);
          }
        } catch (_) {
          yield const Failure<UserProfile>(
            message: 'Could not load profile.',
            code: 'PROFILE_WATCH_FAILED',
          );
        }
      }
    } on FirebaseException catch (error) {
      yield Failure<UserProfile>(
        message: error.message ?? 'Could not watch profile.',
        code: error.code,
      );
    } catch (_) {
      yield const Failure<UserProfile>(
        message: 'Could not watch profile.',
        code: 'PROFILE_WATCH_FAILED',
      );
    }
  }
}
