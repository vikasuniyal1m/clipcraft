// WHAT'S NEW — three compact cards visible on one screen (InShot-style).

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/utils/adaptive_layout.dart';
import '../models/sticker.dart';
import '../models/whats_new_pack.dart';
import 'whats_new_pack_sheet.dart';

/// Compact What's New row — all cards fit on one phone screen.
class WhatsNewSection extends StatelessWidget {
  /// Creates the section.
  const WhatsNewSection({
    super.key,
    this.items = EditorHomeTheme.whatsNewCards,
    this.onViewAll,
    this.onAddSticker,
  });

  /// Promo cards to render.
  final List<EditorHomeWhatsNewCard> items;

  /// Called when ALL > is tapped (after hub closes without a sticker).
  final VoidCallback? onViewAll;

  /// Called with a catalog sticker id when user taps Add to video.
  final Future<void> Function(String stickerId)? onAddSticker;

  Future<void> _openPack(
    BuildContext context,
    EditorHomeWhatsNewCard item,
  ) async {
    HapticFeedback.selectionClick();
    final pack = WhatsNewPack.forCard(item) ??
        WhatsNewCatalog.byPackKey(item.packId) ??
        (items.isNotEmpty
            ? WhatsNewCatalog.packs[
                items.indexOf(item).clamp(0, WhatsNewCatalog.packs.length - 1)]
            : null);
    if (pack == null || !context.mounted) return;

    final stickerId =
        await showWhatsNewPackSheet(context: context, pack: pack);
    if (!context.mounted) return;
    if (stickerId != null) {
      await onAddSticker?.call(stickerId);
    }
  }

  Future<void> _openAll(BuildContext context) async {
    HapticFeedback.selectionClick();
    if (onViewAll != null) {
      onViewAll!();
      return;
    }
    final stickerId = await showWhatsNewHubSheet(context: context);
    if (!context.mounted) return;
    if (stickerId != null) {
      await onAddSticker?.call(stickerId);
    }
  }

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
              onPressed: () => _openAll(context),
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
                  onTap: () => _openPack(context, items[i]),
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
    required this.onTap,
  });

  final EditorHomeWhatsNewCard item;
  final double imageHeight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final textTheme = Theme.of(context).textTheme;
    final radius = AdaptiveLayout.s(context, home.featureCardRadius);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(radius),
            child: Ink(
              height: imageHeight,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                boxShadow: [
                  BoxShadow(
                    color: home.cardShadowColor,
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(radius),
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
                                ? const [0.45, 1.0]
                                : null,
                          ),
                        ),
                      ),
                    Positioned(
                      left: 4,
                      right: 4,
                      bottom: 6,
                      child: _CardStickerPreview(item: item),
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

class _CardStickerPreview extends StatelessWidget {
  const _CardStickerPreview({required this.item});

  final EditorHomeWhatsNewCard item;

  @override
  Widget build(BuildContext context) {
    final pack = WhatsNewPack.forCard(item);
    final images = pack?.stickers
            .where((s) => s.type == StickerType.image)
            .take(4)
            .toList() ??
        const [];

    if (images.isNotEmpty) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final s in images)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: CachedNetworkImage(
                imageUrl: s.thumbnail,
                width: AdaptiveLayout.s(context, 18),
                height: AdaptiveLayout.s(context, 18),
                fit: BoxFit.contain,
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
        ],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final g in item.previewGlyphs.take(4))
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 1),
            child: Text(
              g,
              style: TextStyle(
                fontSize: AdaptiveLayout.s(context, 16),
                shadows: const [
                  Shadow(blurRadius: 4, color: Color(0x66000000)),
                ],
              ),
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
