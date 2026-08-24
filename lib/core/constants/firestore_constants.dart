// Firestore collection and field name constants.
//
// Keep repository code free of magic strings — add new collections here.

/// Central registry of Firestore collection names and common field keys.
abstract final class FirestoreConstants {
  /// User profiles collection (document id = Firebase Auth uid).
  static const String profiles = 'profiles';

  /// Soft-delete flag field used across documents.
  static const String isDeleted = 'isDeleted';

  /// Creation timestamp field (store as Firestore Timestamp).
  static const String createdAt = 'createdAt';

  /// Last-update timestamp field (store as Firestore Timestamp).
  static const String updatedAt = 'updatedAt';

  /// FCM device token field on profile documents.
  static const String fcmToken = 'fcmToken';

  /// Profile avatar download URL field.
  static const String photoUrl = 'photoUrl';

  /// Storage path prefix for profile images: `profiles/{uid}/...`.
  static String profileStoragePath(String uid) => '$profiles/$uid';
}
