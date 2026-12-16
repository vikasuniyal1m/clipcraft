// InShot-style What's New pack browser — real image/GIF stickers + add flow.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../../core/utils/adaptive_layout.dart';
import '../../../core/widgets/custom_button.dart';
import '../models/sticker.dart';
import '../models/whats_new_pack.dart';

/// Opens a pack sheet. Returns the selected sticker id when user taps Add.
Future<String?> showWhatsNewPackSheet({
  required BuildContext context,
  required WhatsNewPack pack,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (context) => _WhatsNewPackSheet(pack: pack),
  );
}

/// Opens the ALL hub. Returns sticker id if user adds from a nested pack.
Future<String?> showWhatsNewHubSheet({
  required BuildContext context,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (context) => const _WhatsNewHubSheet(),
  );
}

class _WhatsNewPackSheet extends StatefulWidget {
  const _WhatsNewPackSheet({required this.pack});

  final WhatsNewPack pack;

  @override
  State<_WhatsNewPackSheet> createState() => _WhatsNewPackSheetState();
}

class _WhatsNewPackSheetState extends State<_WhatsNewPackSheet> {
  String? _selectedId;

  WhatsNewPack get pack => widget.pack;

  List<Sticker> get _unique => _dedupeStickers(pack.stickers);

  void _confirm() {
    final id = _selectedId ?? _unique.firstOrNull?.id;
    if (id == null) return;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(id);
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final textTheme = Theme.of(context).textTheme;
    final height = MediaQuery.sizeOf(context).height * 0.88;
    final unique = _unique;
    final canAdd = unique.isNotEmpty;

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: home.createCardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: home.sectionLabelColor.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      AdaptiveLayout.s(context, 16),
                      AdaptiveLayout.s(context, 16),
                      AdaptiveLayout.s(context, 16),
                      AdaptiveLayout.s(context, 12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(
                            AdaptiveLayout.s(context, home.featureCardRadius),
                          ),
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                CachedNetworkImage(
                                  imageUrl: pack.heroImageUrl,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) => DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: pack.accentGradient,
                                      ),
                                    ),
                                  ),
                                ),
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: [
                                        Colors.transparent,
                                        Colors.black.withValues(alpha: 0.55),
                                      ],
                                    ),
                                  ),
                                ),
                                if (pack.badge != null)
                                  Positioned(
                                    top: 12,
                                    right: 12,
                                    child: _Badge(label: pack.badge!),
                                  ),
                                Positioned(
                                  left: 16,
                                  right: 16,
                                  bottom: 14,
                                  child: Row(
                                    children: [
                                      for (final g
                                          in pack.previewGlyphs.take(5))
                                        Padding(
                                          padding:
                                              const EdgeInsets.only(right: 6),
                                          child: Text(
                                            g,
                                            style:
                                                const TextStyle(fontSize: 28),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(height: AdaptiveLayout.s(context, 14)),
                        Text(
                          pack.title,
                          style: textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: home.brandTextColor,
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          pack.subtitle,
                          style: textTheme.bodyMedium?.copyWith(
                            color: home.sectionLabelColor,
                            height: 1.35,
                          ),
                        ),
                        SizedBox(height: AdaptiveLayout.s(context, 8)),
                        Text(
                          '${unique.length} stickers · tap one, then Add to video',
                          style: textTheme.labelMedium?.copyWith(
                            color: home.linkTextColor,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.symmetric(
                    horizontal: AdaptiveLayout.s(context, 16),
                  ),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: AdaptiveLayout.isTablet(context) ? 6 : 4,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final sticker = unique[index];
                        final selected = sticker.id == _selectedId;
                        return _StickerTile(
                          sticker: sticker,
                          home: home,
                          selected: selected,
                          tintBlue: pack.id == WhatsNewPackId.blueEmoji &&
                              sticker.type == StickerType.image,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedId = sticker.id);
                          },
                        );
                      },
                      childCount: unique.length,
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(height: AdaptiveLayout.s(context, 88)),
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                AdaptiveLayout.s(context, 16),
                8,
                AdaptiveLayout.s(context, 16),
                AdaptiveLayout.s(context, 12),
              ),
              child: CustomButton(
                label: _selectedId == null
                    ? 'Pick a sticker'
                    : 'Add to video',
                onPressed: canAdd && _selectedId != null ? _confirm : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WhatsNewHubSheet extends StatelessWidget {
  const _WhatsNewHubSheet();

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final textTheme = Theme.of(context).textTheme;
    final height = MediaQuery.sizeOf(context).height * 0.86;
    final packs = WhatsNewCatalog.packs;

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: home.createCardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: home.sectionLabelColor.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(
              AdaptiveLayout.s(context, 16),
              AdaptiveLayout.s(context, 16),
              AdaptiveLayout.s(context, 8),
              AdaptiveLayout.s(context, 8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    "WHAT'S NEW",
                    style: home.sectionLabelStyle(textTheme),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close, color: home.brandTextColor),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: EdgeInsets.fromLTRB(
                AdaptiveLayout.s(context, 16),
                4,
                AdaptiveLayout.s(context, 16),
                AdaptiveLayout.s(context, 24),
              ),
              itemCount: packs.length,
              separatorBuilder: (_, __) =>
                  SizedBox(height: AdaptiveLayout.s(context, 12)),
              itemBuilder: (context, index) {
                final pack = packs[index];
                return _HubPackTile(
                  pack: pack,
                  onTap: () async {
                    final stickerId = await showWhatsNewPackSheet(
                      context: context,
                      pack: pack,
                    );
                    if (!context.mounted) return;
                    if (stickerId != null) {
                      Navigator.of(context).pop(stickerId);
                    }
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _HubPackTile extends StatelessWidget {
  const _HubPackTile({required this.pack, required this.onTap});

  final WhatsNewPack pack;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(
          AdaptiveLayout.s(context, home.featureCardRadius),
        ),
        child: Ink(
          height: AdaptiveLayout.s(context, 108),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(
              AdaptiveLayout.s(context, home.featureCardRadius),
            ),
            boxShadow: [
              BoxShadow(
                color: home.cardShadowColor,
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(
              AdaptiveLayout.s(context, home.featureCardRadius),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CachedNetworkImage(
                  imageUrl: pack.heroImageUrl,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: pack.accentGradient),
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Colors.black.withValues(alpha: 0.65),
                        Colors.black.withValues(alpha: 0.15),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (pack.badge != null) ...[
                              _Badge(label: pack.badge!),
                              const SizedBox(height: 6),
                            ],
                            Text(
                              pack.title,
                              style: textTheme.titleMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              pack.subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                color: Colors.white.withValues(alpha: 0.9),
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Show first 3 pack sticker thumbnails (real images).
                      Row(
                        children: [
                          for (final s in pack.stickers
                              .where((x) => x.type == StickerType.image)
                              .take(3))
                            Padding(
                              padding: const EdgeInsets.only(left: 4),
                              child: CachedNetworkImage(
                                imageUrl: s.thumbnail,
                                width: 28,
                                height: 28,
                                fit: BoxFit.contain,
                                errorWidget: (_, __, ___) => Text(
                                  (s.metadata?['glyph'] as String?) ?? '⭐',
                                  style: const TextStyle(fontSize: 20),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StickerTile extends StatelessWidget {
  const _StickerTile({
    required this.sticker,
    required this.home,
    required this.selected,
    required this.onTap,
    this.tintBlue = false,
  });

  final Sticker sticker;
  final EditorHomeTheme home;
  final bool selected;
  final VoidCallback onTap;
  final bool tintBlue;

  @override
  Widget build(BuildContext context) {
    final borderColor = selected
        ? home.linkTextColor
        : home.linkTextColor.withValues(alpha: 0.12);

    Widget thumb;
    if (sticker.isLottie) {
      thumb = Lottie.asset(
        sticker.source,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Icon(
          Icons.animation,
          color: home.linkTextColor,
          size: 28,
        ),
      );
    } else if (sticker.isEmoji) {
      thumb = Text(sticker.source, style: const TextStyle(fontSize: 28));
    } else {
      // Real PNG / GIF stickers.
      Widget image = CachedNetworkImage(
        imageUrl: sticker.thumbnail.isNotEmpty
            ? sticker.thumbnail
            : sticker.source,
        fit: BoxFit.contain,
        placeholder: (_, __) => const Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
        errorWidget: (_, __, ___) => Icon(
          sticker.isGif ? Icons.gif_box_rounded : Icons.sticky_note_2_outlined,
          color: home.linkTextColor,
        ),
      );
      if (tintBlue) {
        image = ColorFiltered(
          colorFilter: const ColorFilter.matrix(<double>[
            0.4, 0.2, 0.8, 0, 20,
            0.2, 0.5, 0.9, 0, 30,
            0.6, 0.5, 1.2, 0, 60,
            0, 0, 0, 1, 0,
          ]),
          child: image,
        );
      }
      thumb = image;
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          decoration: BoxDecoration(
            color: home.pageBackground.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: borderColor,
              width: selected ? 2.5 : 1,
            ),
          ),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.all(10),
                child: Center(child: thumb),
              ),
              if (sticker.isGif)
                Positioned(
                  top: 4,
                  right: 4,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEC4899),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'GIF',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 8,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              if (selected)
                Positioned(
                  bottom: 4,
                  right: 4,
                  child: Icon(
                    Icons.check_circle,
                    size: 18,
                    color: home.linkTextColor,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
      ),
    );
  }
}

List<Sticker> _dedupeStickers(List<Sticker> input) {
  final seen = <String>{};
  final out = <Sticker>[];
  for (final s in input) {
    if (seen.add(s.id)) out.add(s);
  }
  return out;
}
