// WHAT'S NEW — three compact cards visible on one screen (InShot-style).

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/utils/adaptive_layout.dart';

/// Compact What's New row — all cards fit on one phone screen.
class WhatsNewSection extends StatelessWidget {
  /// Creates the section.
  const WhatsNewSection({
    super.key,
    this.items = EditorHomeTheme.whatsNewCards,
    this.onViewAll,
  });

  /// Promo cards to render.
  final List<EditorHomeWhatsNewCard> items;

  /// Called when ALL > is tapped.
  final VoidCallback? onViewAll;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              "WHAT'S NEW",
              style: home.sectionLabelStyle(textTheme),
            ),
            const Spacer(),
            TextButton(
              onPressed: onViewAll ??
                  () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('More features coming soon'),
                      ),
                    );
                  },
              style: TextButton.styleFrom(
                foregroundColor: home.linkTextColor,
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'ALL >',
                style: textTheme.labelLarge?.copyWith(
                  color: home.linkTextColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: AdaptiveLayout.s(context, 12)),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) SizedBox(width: AdaptiveLayout.s(context, 10)),
              Expanded(
                child: _FeatureImageCard(
                  item: items[i],
                  imageHeight: AdaptiveLayout.s(
                    context,
                    home.whatsNewCardHeight,
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _FeatureImageCard extends StatelessWidget {
  const _FeatureImageCard({
    required this.item,
    required this.imageHeight,
  });

  final EditorHomeWhatsNewCard item;
  final double imageHeight;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: imageHeight,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(
              AdaptiveLayout.s(context, home.featureCardRadius),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CachedNetworkImage(
                  imageUrl: item.imageUrl,
                  fit: BoxFit.cover,
                  memCacheWidth: (AdaptiveLayout.s(context, 160) *
                          MediaQuery.devicePixelRatioOf(context))
                      .round(),
                  placeholder: (context, url) => _GradientFallback(
                    gradient: item.fallbackGradient,
                  ),
                  errorWidget: (context, url, error) => _GradientFallback(
                    gradient: item.fallbackGradient,
                    icon: item.fallbackIcon,
                  ),
                ),
                if (item.overlayGradient.isNotEmpty)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: item.overlayGradient,
                        stops: item.overlayGradient.length == 2
                            ? const [0.55, 1.0]
                            : null,
                      ),
                    ),
                  ),
                if (item.badge != null)
                  Positioned(
                    top: 6,
                    right: 6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        item.badge!,
                        style: textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppConstants.compactPadding / 2),
        Text(
          item.title,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: home.brandTextColor,
            height: 1.15,
          ),
        ),
      ],
    );
  }
}

class _GradientFallback extends StatelessWidget {
  const _GradientFallback({
    required this.gradient,
    this.icon,
  });

  final List<Color> gradient;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradient,
        ),
      ),
      child: icon == null
          ? null
          : Center(
              child: Icon(
                icon,
                color: Colors.white.withValues(alpha: 0.85),
                size: 36,
              ),
            ),
    );
  }
}
