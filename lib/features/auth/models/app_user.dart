// Domain user model for the auth feature.
//
// Maps from Firebase [User] fields used across the starter kit.

/// App-facing representation of an authenticated user.
///
/// Keeps Firebase types out of UI / provider layers.
class AppUser {
  /// Creates an [AppUser].
  ///
  /// [uid] — Firebase user id (required).
  /// [email] — Email address when using email/password auth.
  /// [phone] — Phone number when using phone OTP auth.
  /// [displayName] — Optional display name from the Firebase profile.
  const AppUser({
    required this.uid,
    this.email,
    this.phone,
    this.displayName,
  });

  /// Firebase Auth unique user id.
  final String uid;

  /// User email, if available.
  final String? email;

  /// User phone number, if available.
  final String? phone;

  /// Optional display name.
  final String? displayName;

  /// Builds an [AppUser] from a Firebase Auth user-like map of fields.
  ///
  /// Prefer [AppUser.fromFirebaseUser] when a `User` instance is available.
  factory AppUser.fromJson(Map<String, dynamic> json) {
    return AppUser(
      uid: json['uid'] as String,
      email: json['email'] as String?,
      phone: json['phone'] as String?,
      displayName: json['displayName'] as String?,
    );
  }

  /// Serializes this user to a JSON map.
  Map<String, dynamic> toJson() {
    return {
      'uid': uid,
      'email': email,
      'phone': phone,
      'displayName': displayName,
    };
  }

  @override
  String toString() =>
      'AppUser(uid: $uid, email: $email, phone: $phone, displayName: $displayName)';
}
