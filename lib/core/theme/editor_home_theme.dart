// Editor home styling — change this file to rebrand the InShot-style landing UI.
//
// Widgets read values via [EditorHomeTheme.of] / [context.editorHomeTheme].
// Registered on [ThemeData.extensions] in [AppTheme] (light + dark).

import 'package:flutter/material.dart';

/// Semantic colors, typography, and layout for the editor home screen.
///
/// Update [EditorHomeTheme.light] (and [dark]) to change branding app-wide
/// on the projects landing tab without touching individual widgets.
@immutable
class EditorHomeTheme extends ThemeExtension<EditorHomeTheme> {
  /// Creates an [EditorHomeTheme].
  const EditorHomeTheme({
    required this.brandTitle,
    required this.pageBackgroundGradientStart,
    required this.pageBackgroundGradientEnd,
    required this.brandTextColor,
    required this.sectionLabelColor,
    required this.linkTextColor,
    required this.actionVideoColor,
    required this.actionPhotoColor,
    required this.actionCollageColor,
    required this.actionIconColor,
    required this.actionLabelColor,
    required this.createCardColor,
    required this.createCardRadius,
    required this.actionCircleSize,
    required this.doodleColor,
    required this.doodleOpacity,
    required this.doodleBaseSize,
    required this.doodleAnimationSeconds,
    required this.doodleDriftAmount,
    required this.featureCardSize,
    required this.featureCardRadius,
    required this.sectionLetterSpacing,
    required this.proIconColor,
    required this.cardShadowColor,
    required this.homeContentTopSpacing,
    required this.whatsNewCardHeight,
  });

  /// App name shown in the home header (change here only).
  final String brandTitle;

  /// Screen gradient — top-left.
  final Color pageBackgroundGradientStart;

  /// Screen gradient — bottom-right.
  final Color pageBackgroundGradientEnd;

  /// Header logo text.
  final Color brandTextColor;

  /// Section headers such as CREATE NEW, WHAT'S NEW.
  final Color sectionLabelColor;

  /// Trailing links such as ALL >.
  final Color linkTextColor;

  /// Video action circle.
  final Color actionVideoColor;

  /// Photo action circle.
  final Color actionPhotoColor;

  /// Collage action circle.
  final Color actionCollageColor;

  /// Icons inside action circles.
  final Color actionIconColor;

  /// Labels under action circles.
  final Color actionLabelColor;

  /// Card behind create actions.
  final Color createCardColor;

  /// Corner radius for the create card.
  final double createCardRadius;

  /// Diameter of Video / Photo / Collage circles.
  final double actionCircleSize;

  /// Floating doodle tint.
  final Color doodleColor;

  /// Opacity applied to background doodles.
  final double doodleOpacity;

  /// Average icon size for floating background doodles.
  final double doodleBaseSize;

  /// Sink / tilt response speed (lower = faster fall toward gravity).
  final double doodleAnimationSeconds;

  /// Idle wobble amplitude while doodles rest against a wall (logical pixels).
  final double doodleDriftAmount;

  /// Width/height of What's New cards.
  final double featureCardSize;

  /// Corner radius for feature cards.
  final double featureCardRadius;

  /// Letter spacing for uppercase section labels.
  final double sectionLetterSpacing;

  /// Crown / Pro icon tint.
  final Color proIconColor;

  /// Soft shadow under the create card.
  final Color cardShadowColor;

  /// Extra top spacing to push home content lower on screen.
  final double homeContentTopSpacing;

  /// Height of each What's New image card.
  final double whatsNewCardHeight;

  /// Hand-drawn doodle SVG paths — each entry is a unique shape.
  static const String doodleCoffeeAsset = 'assets/doodles/coffee_doodle.svg';
  static const String doodleMusicAsset = 'assets/doodles/music_note_doodle.svg';
  static const String doodleStarAsset = 'assets/doodles/star_doodle.svg';
  static const String doodleHeartAsset = 'assets/doodles/heart_doodle.svg';
  static const String doodleCameraAsset = 'assets/doodles/camera_doodle.svg';
  static const String doodleClapperAsset = 'assets/doodles/clapper_doodle.svg';
  static const String doodleSparkleAsset = 'assets/doodles/sparkle_doodle.svg';
  static const String doodleCloudAsset = 'assets/doodles/cloud_doodle.svg';
  static const String doodleSunAsset = 'assets/doodles/sun_doodle.svg';
  static const String doodleMoonAsset = 'assets/doodles/moon_doodle.svg';
  static const String doodleFlowerAsset = 'assets/doodles/flower_doodle.svg';
  static const String doodleBoltAsset = 'assets/doodles/bolt_doodle.svg';
  static const String doodleBalloonAsset = 'assets/doodles/balloon_doodle.svg';
  static const String doodlePencilAsset = 'assets/doodles/pencil_doodle.svg';

  /// All unique doodle assets (one shape each — no duplicates on screen).
  static const List<String> doodleAssets = [
    doodleCoffeeAsset,
    doodleMusicAsset,
    doodleStarAsset,
    doodleHeartAsset,
    doodleCameraAsset,
    doodleClapperAsset,
    doodleSparkleAsset,
    doodleCloudAsset,
    doodleSunAsset,
    doodleMoonAsset,
    doodleFlowerAsset,
    doodleBoltAsset,
    doodleBalloonAsset,
    doodlePencilAsset,
  ];

  /// What's New promo cards — title + background image URL.
  static const List<EditorHomeWhatsNewCard> whatsNewCards = [
    EditorHomeWhatsNewCard(
      title: 'BLUEMOJI',
      packId: 'blueEmoji',
      imageUrl:
          'https://images.unsplash.com/photo-1620917659427-a086e722ee30?auto=format&fit=crop&w=600&q=80',
      overlayGradient: [Color(0x00000000), Color(0x33000000)],
      fallbackGradient: [Color(0xFF93C5FD), Color(0xFF818CF8)],
      fallbackIcon: Icons.emoji_emotions_outlined,
      previewGlyphs: ['😎', '🥶', '💙', '✨'],
    ),
    EditorHomeWhatsNewCard(
      title: 'SWEET COOKIES',
      packId: 'sweetCookies',
      imageUrl:
          'https://images.unsplash.com/photo-1558961363-fa8fdf82db35?auto=format&fit=crop&w=600&q=80',
      overlayGradient: [Color(0x00000000), Color(0x33000000)],
      fallbackGradient: [Color(0xFFFBCFE8), Color(0xFFF9A8D4)],
      fallbackIcon: Icons.cookie_outlined,
      previewGlyphs: ['🍪', '🍩', '🧁', '🍰'],
    ),
    EditorHomeWhatsNewCard(
      title: 'NEW & FEATURED',
      packId: 'newFeatured',
      imageUrl:
          'https://images.unsplash.com/photo-1618005182384-a83a8bd57fbe?auto=format&fit=crop&w=600&q=80',
      overlayGradient: [Color(0x00000000), Color(0x40000000)],
      fallbackGradient: [Color(0xFFFDBA74), Color(0xFFFB923C)],
      fallbackIcon: Icons.auto_awesome,
      badge: 'New',
      previewGlyphs: ['✨', '🔥', '🎉', '⭐'],
    ),
  ];

  /// Fallback solid background (e.g. recent project thumb).
  Color get pageBackground => pageBackgroundGradientStart;

  /// Aurora Studio — blush → violet gradient, tri-color actions.
  static const EditorHomeTheme light = EditorHomeTheme(
    brandTitle: 'ClipKit',
    pageBackgroundGradientStart: Color(0xFFFFF0F6),
    pageBackgroundGradientEnd: Color(0xFFC4B5FD),
    brandTextColor: Color(0xFF3B0764),
    sectionLabelColor: Color(0xFF5B21B6),
    linkTextColor: Color(0xFF7C3AED),
    actionVideoColor: Color(0xFF7C3AED),
    actionPhotoColor: Color(0xFFEC4899),
    actionCollageColor: Color(0xFFF97316),
    actionIconColor: Colors.white,
    actionLabelColor: Color(0xFF6B21A8),
    createCardColor: Color(0xFFFCFAFF),
    createCardRadius: 28,
    actionCircleSize: 72,
    doodleColor: Color(0xFFA78BFA),
    doodleOpacity: 0.52,
    doodleBaseSize: 44,
    doodleAnimationSeconds: 6,
    doodleDriftAmount: 16,
    featureCardSize: 132,
    featureCardRadius: 18,
    sectionLetterSpacing: 1.4,
    proIconColor: Color(0xFFFBBF24),
    cardShadowColor: Color(0x337C3AED),
    homeContentTopSpacing: 48,
    whatsNewCardHeight: 104,
  );

  /// Midnight Studio — deep violet noir with neon accents.
  static const EditorHomeTheme dark = EditorHomeTheme(
    brandTitle: 'ClipKit',
    pageBackgroundGradientStart: Color(0xFF1E1B4B),
    pageBackgroundGradientEnd: Color(0xFF581C87),
    brandTextColor: Color(0xFFF5F3FF),
    sectionLabelColor: Color(0xFFC4B5FD),
    linkTextColor: Color(0xFFA78BFA),
    actionVideoColor: Color(0xFF8B5CF6),
    actionPhotoColor: Color(0xFFF472B6),
    actionCollageColor: Color(0xFFFB923C),
    actionIconColor: Colors.white,
    actionLabelColor: Color(0xFFDDD6FE),
    createCardColor: Color(0xFF2E1065),
    createCardRadius: 28,
    actionCircleSize: 72,
    doodleColor: Color(0xFF7C3AED),
    doodleOpacity: 0.38,
    doodleBaseSize: 44,
    doodleAnimationSeconds: 6,
    doodleDriftAmount: 16,
    featureCardSize: 132,
    featureCardRadius: 18,
    sectionLetterSpacing: 1.4,
    proIconColor: Color(0xFFFCD34D),
    cardShadowColor: Color(0x4D000000),
    homeContentTopSpacing: 48,
    whatsNewCardHeight: 104,
  );

  /// Resolves the extension from [context], falling back to [light].
  static EditorHomeTheme of(BuildContext context) {
    return Theme.of(context).extension<EditorHomeTheme>() ?? light;
  }

  /// Full-screen background gradient.
  LinearGradient get pageGradient => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          pageBackgroundGradientStart,
          pageBackgroundGradientEnd,
        ],
      );

  /// Section label style derived from tokens + [ThemeData.textTheme].
  TextStyle sectionLabelStyle(TextTheme textTheme) {
    return (textTheme.labelLarge ?? const TextStyle()).copyWith(
      color: sectionLabelColor,
      fontWeight: FontWeight.w700,
      letterSpacing: sectionLetterSpacing,
    );
  }

  /// Brand title in the header.
  TextStyle brandTitleStyle(TextTheme textTheme) {
    return (textTheme.headlineMedium ?? const TextStyle()).copyWith(
      color: brandTextColor,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.5,
    );
  }

  @override
  EditorHomeTheme copyWith({
    String? brandTitle,
    Color? pageBackgroundGradientStart,
    Color? pageBackgroundGradientEnd,
    Color? brandTextColor,
    Color? sectionLabelColor,
    Color? linkTextColor,
    Color? actionVideoColor,
    Color? actionPhotoColor,
    Color? actionCollageColor,
    Color? actionIconColor,
    Color? actionLabelColor,
    Color? createCardColor,
    double? createCardRadius,
    double? actionCircleSize,
    Color? doodleColor,
    double? doodleOpacity,
    double? doodleBaseSize,
    double? doodleAnimationSeconds,
    double? doodleDriftAmount,
    double? featureCardSize,
    double? featureCardRadius,
    double? sectionLetterSpacing,
    Color? proIconColor,
    Color? cardShadowColor,
    double? homeContentTopSpacing,
    double? whatsNewCardHeight,
  }) {
    return EditorHomeTheme(
      brandTitle: brandTitle ?? this.brandTitle,
      pageBackgroundGradientStart:
          pageBackgroundGradientStart ?? this.pageBackgroundGradientStart,
      pageBackgroundGradientEnd:
          pageBackgroundGradientEnd ?? this.pageBackgroundGradientEnd,
      brandTextColor: brandTextColor ?? this.brandTextColor,
      sectionLabelColor: sectionLabelColor ?? this.sectionLabelColor,
      linkTextColor: linkTextColor ?? this.linkTextColor,
      actionVideoColor: actionVideoColor ?? this.actionVideoColor,
      actionPhotoColor: actionPhotoColor ?? this.actionPhotoColor,
      actionCollageColor: actionCollageColor ?? this.actionCollageColor,
      actionIconColor: actionIconColor ?? this.actionIconColor,
      actionLabelColor: actionLabelColor ?? this.actionLabelColor,
      createCardColor: createCardColor ?? this.createCardColor,
      createCardRadius: createCardRadius ?? this.createCardRadius,
      actionCircleSize: actionCircleSize ?? this.actionCircleSize,
      doodleColor: doodleColor ?? this.doodleColor,
      doodleOpacity: doodleOpacity ?? this.doodleOpacity,
      doodleBaseSize: doodleBaseSize ?? this.doodleBaseSize,
      doodleAnimationSeconds:
          doodleAnimationSeconds ?? this.doodleAnimationSeconds,
      doodleDriftAmount: doodleDriftAmount ?? this.doodleDriftAmount,
      featureCardSize: featureCardSize ?? this.featureCardSize,
      featureCardRadius: featureCardRadius ?? this.featureCardRadius,
      sectionLetterSpacing:
          sectionLetterSpacing ?? this.sectionLetterSpacing,
      proIconColor: proIconColor ?? this.proIconColor,
      cardShadowColor: cardShadowColor ?? this.cardShadowColor,
      homeContentTopSpacing:
          homeContentTopSpacing ?? this.homeContentTopSpacing,
      whatsNewCardHeight: whatsNewCardHeight ?? this.whatsNewCardHeight,
    );
  }

  @override
  EditorHomeTheme lerp(ThemeExtension<EditorHomeTheme>? other, double t) {
    if (other is! EditorHomeTheme) return this;
    return EditorHomeTheme(
      brandTitle: t < 0.5 ? brandTitle : other.brandTitle,
      pageBackgroundGradientStart: Color.lerp(
        pageBackgroundGradientStart,
        other.pageBackgroundGradientStart,
        t,
      )!,
      pageBackgroundGradientEnd: Color.lerp(
        pageBackgroundGradientEnd,
        other.pageBackgroundGradientEnd,
        t,
      )!,
      brandTextColor: Color.lerp(brandTextColor, other.brandTextColor, t)!,
      sectionLabelColor:
          Color.lerp(sectionLabelColor, other.sectionLabelColor, t)!,
      linkTextColor: Color.lerp(linkTextColor, other.linkTextColor, t)!,
      actionVideoColor:
          Color.lerp(actionVideoColor, other.actionVideoColor, t)!,
      actionPhotoColor:
          Color.lerp(actionPhotoColor, other.actionPhotoColor, t)!,
      actionCollageColor:
          Color.lerp(actionCollageColor, other.actionCollageColor, t)!,
      actionIconColor: Color.lerp(actionIconColor, other.actionIconColor, t)!,
      actionLabelColor:
          Color.lerp(actionLabelColor, other.actionLabelColor, t)!,
      createCardColor: Color.lerp(createCardColor, other.createCardColor, t)!,
      createCardRadius:
          createCardRadius + (other.createCardRadius - createCardRadius) * t,
      actionCircleSize:
          actionCircleSize + (other.actionCircleSize - actionCircleSize) * t,
      doodleColor: Color.lerp(doodleColor, other.doodleColor, t)!,
      doodleOpacity: doodleOpacity + (other.doodleOpacity - doodleOpacity) * t,
      doodleBaseSize:
          doodleBaseSize + (other.doodleBaseSize - doodleBaseSize) * t,
      doodleAnimationSeconds: doodleAnimationSeconds +
          (other.doodleAnimationSeconds - doodleAnimationSeconds) * t,
      doodleDriftAmount:
          doodleDriftAmount + (other.doodleDriftAmount - doodleDriftAmount) * t,
      featureCardSize:
          featureCardSize + (other.featureCardSize - featureCardSize) * t,
      featureCardRadius:
          featureCardRadius + (other.featureCardRadius - featureCardRadius) * t,
      sectionLetterSpacing: sectionLetterSpacing +
          (other.sectionLetterSpacing - sectionLetterSpacing) * t,
      proIconColor: Color.lerp(proIconColor, other.proIconColor, t)!,
      cardShadowColor: Color.lerp(cardShadowColor, other.cardShadowColor, t)!,
      homeContentTopSpacing: homeContentTopSpacing +
          (other.homeContentTopSpacing - homeContentTopSpacing) * t,
      whatsNewCardHeight:
          whatsNewCardHeight + (other.whatsNewCardHeight - whatsNewCardHeight) * t,
    );
  }
}

/// Convenience accessor for [EditorHomeTheme.of].
extension EditorHomeThemeContext on BuildContext {
  /// Editor home tokens for this [BuildContext].
  EditorHomeTheme get editorHomeTheme => EditorHomeTheme.of(this);
}

/// What's New card — title + background image (configured in [EditorHomeTheme]).
class EditorHomeWhatsNewCard {
  /// Creates a promo card config.
  const EditorHomeWhatsNewCard({
    required this.title,
    required this.imageUrl,
    required this.overlayGradient,
    required this.fallbackGradient,
    this.packId,
    this.fallbackIcon,
    this.badge,
    this.previewGlyphs = const [],
  });

  /// Display title under the card image.
  final String title;

  /// Remote or asset image shown as card background.
  final String imageUrl;

  /// Light bottom scrim on the image (keep transparent to show photo).
  final List<Color> overlayGradient;

  /// Shown while loading or if the image fails.
  final List<Color> fallbackGradient;

  /// Optional icon on the fallback gradient.
  final IconData? fallbackIcon;

  /// Optional badge (e.g. "New").
  final String? badge;

  /// Maps to [WhatsNewPackId] name (`blueEmoji`, `sweetCookies`, …).
  final String? packId;

  /// Emoji previews overlaid on the card (InShot-style).
  final List<String> previewGlyphs;
}