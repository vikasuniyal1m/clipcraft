// Abstract profile repository contract (Dependency Inversion).

import '../../../core/api/api_result.dart';
import '../models/user_profile.dart';

/// Contract for Firestore profile CRUD.
abstract class IProfileRepository {
  /// Creates a profile document.
  Future<Result<void>> createProfile(UserProfile profile);

  /// Reads a profile by uid.
  Future<Result<UserProfile>> getProfile(String uid);

  /// Merges [data] into the profile document, creating it if missing.
  Future<Result<void>> updateProfile(String uid, Map<String, dynamic> data);

  /// Soft-deletes a profile.
  Future<Result<void>> deleteProfile(String uid);

  /// Watches a profile document in realtime.
  Stream<Result<UserProfile>> watchProfile(String uid);
}
