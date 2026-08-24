// User profile domain model for the Firestore CRUD sample feature.
//
// Collection: `profiles` (document id = Firebase Auth uid).

import 'package:cloud_firestore/cloud_firestore.dart';

/// A user profile document stored in Firestore.
///
/// Includes soft-delete via [isDeleted] and timestamps as [DateTime]
/// (serialized to Firestore [Timestamp] in [toFirestore]).
class UserProfile {
  /// Creates a [UserProfile].
  ///
  /// [uid] — Same as Firebase Auth uid / document id.
  /// [name] — Display name.
  /// [bio] — Short bio text.
  /// [photoUrl] — Firebase Storage download URL for the avatar.
  /// [createdAt] — When the profile was first created.
  /// [updatedAt] — Last update time; may be null before first update.
  /// [fcmToken] — Optional FCM device token for push notifications.
  /// [isDeleted] — Soft-delete flag; prefer this over hard deletes.
  const UserProfile({
    required this.uid,
    required this.name,
    required this.bio,
    this.photoUrl,
    required this.createdAt,
    this.updatedAt,
    this.fcmToken,
    this.isDeleted = false,
  });

  /// Firebase Auth uid and Firestore document id.
  final String uid;

  /// Display name.
  final String name;

  /// Short biography.
  final String bio;

  /// Avatar download URL from Firebase Storage.
  final String? photoUrl;

  /// Profile creation time.
  final DateTime createdAt;

  /// Last update time.
  final DateTime? updatedAt;

  /// FCM token for this user's device (optional).
  final String? fcmToken;

  /// Soft-delete flag — `true` means the profile is inactive.
  final bool isDeleted;

  /// Builds a [UserProfile] from a plain JSON map (API / local use).
  ///
  /// [json] — Map with string keys; dates may be ISO-8601 strings.
  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      uid: json['uid'] as String,
      name: json['name'] as String? ?? '',
      bio: json['bio'] as String? ?? '',
      photoUrl: json['photoUrl'] as String?,
      createdAt: _parseDateTime(json['createdAt']) ?? DateTime.now(),
      updatedAt: _parseDateTime(json['updatedAt']),
      fcmToken: json['fcmToken'] as String?,
      isDeleted: json['isDeleted'] as bool? ?? false,
    );
  }

  /// Builds a [UserProfile] from a Firestore document snapshot.
  ///
  /// [doc] — Document whose id should match the profile [uid].
  factory UserProfile.fromFirestore(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    if (data == null) {
      throw StateError('Profile document ${doc.id} has no data.');
    }
    return UserProfile(
      uid: doc.id,
      name: data['name'] as String? ?? '',
      bio: data['bio'] as String? ?? '',
      photoUrl: data['photoUrl'] as String?,
      createdAt: _parseTimestamp(data['createdAt']) ?? DateTime.now(),
      updatedAt: _parseTimestamp(data['updatedAt']),
      fcmToken: data['fcmToken'] as String?,
      isDeleted: data['isDeleted'] as bool? ?? false,
    );
  }

  /// Serializes to a plain JSON map (ISO-8601 dates).
  Map<String, dynamic> toJson() {
    return {
      'uid': uid,
      'name': name,
      'bio': bio,
      'photoUrl': photoUrl,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
      'fcmToken': fcmToken,
      'isDeleted': isDeleted,
    };
  }

  /// Serializes for Firestore writes (uses [Timestamp] for dates).
  ///
  /// Omits null [photoUrl] / [fcmToken] / [updatedAt] unless you pass them
  /// explicitly via [updateProfile] partial maps.
  Map<String, dynamic> toFirestore() {
    return {
      'uid': uid,
      'name': name,
      'bio': bio,
      if (photoUrl != null) 'photoUrl': photoUrl,
      'createdAt': Timestamp.fromDate(createdAt),
      if (updatedAt != null) 'updatedAt': Timestamp.fromDate(updatedAt!),
      if (fcmToken != null) 'fcmToken': fcmToken,
      'isDeleted': isDeleted,
    };
  }

  /// Returns a copy with selected fields replaced.
  UserProfile copyWith({
    String? uid,
    String? name,
    String? bio,
    String? photoUrl,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? fcmToken,
    bool? isDeleted,
  }) {
    return UserProfile(
      uid: uid ?? this.uid,
      name: name ?? this.name,
      bio: bio ?? this.bio,
      photoUrl: photoUrl ?? this.photoUrl,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      fcmToken: fcmToken ?? this.fcmToken,
      isDeleted: isDeleted ?? this.isDeleted,
    );
  }

  /// Parses a Firestore [Timestamp] or compatible value to [DateTime].
  static DateTime? _parseTimestamp(dynamic value) {
    if (value == null) return null;
    if (value is Timestamp) return value.toDate();
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }

  /// Parses an ISO date string or [DateTime] from JSON.
  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    if (value is String) return DateTime.tryParse(value);
    return null;
  }
}
