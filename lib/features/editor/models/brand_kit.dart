// User brand kit — colors, font, display name for watermark / outros.

/// Local brand kit stored in SharedPreferences (project-agnostic).
class BrandKit {
  /// Creates a brand kit.
  const BrandKit({
    this.displayName = 'ClipCraft',
    this.primaryColor = '#FF6B6B',
    this.secondaryColor = '#FFFFFF',
    this.fontFamily = 'Montserrat',
    this.logoPath,
  });

  factory BrandKit.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const BrandKit();
    return BrandKit(
      displayName: (json['displayName'] as String?)?.trim().isNotEmpty == true
          ? (json['displayName'] as String).trim()
          : 'ClipCraft',
      primaryColor: json['primaryColor'] as String? ?? '#FF6B6B',
      secondaryColor: json['secondaryColor'] as String? ?? '#FFFFFF',
      fontFamily: json['fontFamily'] as String? ?? 'Montserrat',
      logoPath: json['logoPath'] as String?,
    );
  }

  /// Watermark / outro brand title.
  final String displayName;

  /// Primary brand hex (ARGB or RGB).
  final String primaryColor;

  /// Secondary / text hex.
  final String secondaryColor;

  /// Preferred text font for brand lockups.
  final String fontFamily;

  /// Optional local logo image path.
  final String? logoPath;

  Map<String, dynamic> toJson() => {
        'displayName': displayName,
        'primaryColor': primaryColor,
        'secondaryColor': secondaryColor,
        'fontFamily': fontFamily,
        if (logoPath != null) 'logoPath': logoPath,
      };

  BrandKit copyWith({
    String? displayName,
    String? primaryColor,
    String? secondaryColor,
    String? fontFamily,
    String? logoPath,
    bool clearLogo = false,
  }) {
    return BrandKit(
      displayName: displayName ?? this.displayName,
      primaryColor: primaryColor ?? this.primaryColor,
      secondaryColor: secondaryColor ?? this.secondaryColor,
      fontFamily: fontFamily ?? this.fontFamily,
      logoPath: clearLogo ? null : (logoPath ?? this.logoPath),
    );
  }
}
