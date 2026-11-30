// Reusable gallery chrome — tabs, category bars, chips, grids, tiles.
// Styling reads [EditorHomeTheme]; do not hardcode brand colors here.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../constants/media_gallery_constants.dart';

/// Underline tab label (ALBUM / MATERIAL, VIDEO / PHOTO / ALL).
class GalleryUnderlineTab extends StatelessWidget {
  const GalleryUnderlineTab({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.emphasize = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Larger weight for top source tabs (ALBUM / MATERIAL).
  final bool emphasize;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final theme = Theme.of(context);
    final accent = home.linkTextColor;
    final muted = home.actionLabelColor.withValues(alpha: 0.55);

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: emphasize
                  ? home.sectionLabelStyle(theme.textTheme).copyWith(
                        fontSize: (theme.textTheme.titleMedium?.fontSize ?? 16),
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w600,
                        color: selected ? accent : muted,
                      )
                  : theme.textTheme.labelLarge?.copyWith(
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      letterSpacing: home.sectionLetterSpacing * 0.6,
                      color: selected ? accent : muted,
                    ),
            ),
            const SizedBox(height: 6),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              height: 3,
              width: selected ? (emphasize ? 52 : 36) : 0,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Horizontal scroll of text categories (Material CLIPS / INTRO / …).
class GalleryCategoryBar<T> extends StatelessWidget {
  const GalleryCategoryBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.labelOf,
    required this.onSelected,
    this.height = GalleryLayout.categoryBarHeight,
  });

  final List<T> items;
  final int selectedIndex;
  final String Function(T item) labelOf;
  final ValueChanged<int> onSelected;
  final double height;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final theme = Theme.of(context);
    final accent = home.linkTextColor;
    final muted = home.actionLabelColor.withValues(alpha: 0.5);

    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: GalleryLayout.horizontalPadding,
        ),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 18),
        itemBuilder: (context, index) {
          final selected = index == selectedIndex;
          return GestureDetector(
            onTap: () => onSelected(index),
            behavior: HitTestBehavior.opaque,
            child: Center(
              child: Text(
                labelOf(items[index]),
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                  letterSpacing: home.sectionLetterSpacing * 0.4,
                  color: selected ? accent : muted,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Pill filter chips (Trending, Meme, …).
class GalleryFilterChipBar extends StatelessWidget {
  const GalleryFilterChipBar({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final theme = Theme.of(context);

    return SizedBox(
      height: GalleryLayout.filterChipHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(
          horizontal: GalleryLayout.horizontalPadding,
        ),
        itemCount: labels.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final selected = index == selectedIndex;
          return Material(
            color: selected
                ? home.actionVideoColor
                : home.actionVideoColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => onSelected(index),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Text(
                  labels[index],
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? home.actionIconColor
                        : home.actionLabelColor,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Rounded search field used by Material → CLIPS.
class GallerySearchBar extends StatelessWidget {
  const GallerySearchBar({
    super.key,
    required this.controller,
    required this.hintText,
    this.trailing,
    this.onChanged,
    this.onClear,
  });

  final TextEditingController controller;
  final String hintText;
  final Widget? trailing;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final theme = Theme.of(context);
    final hasText = controller.text.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: GalleryLayout.horizontalPadding,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: SizedBox(
              height: GalleryLayout.searchBarHeight,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: home.createCardColor.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(home.createCardRadius / 2),
                  boxShadow: [
                    BoxShadow(
                      color: home.cardShadowColor.withValues(alpha: 0.28),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.only(left: 14, right: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 22,
                        color: home.linkTextColor.withValues(alpha: 0.7),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: controller,
                          onChanged: onChanged,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: home.brandTextColor,
                            fontWeight: FontWeight.w500,
                          ),
                          cursorColor: home.linkTextColor,
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            hintText: hintText,
                            hintStyle: theme.textTheme.bodyMedium?.copyWith(
                              color:
                                  home.actionLabelColor.withValues(alpha: 0.42),
                            ),
                          ),
                        ),
                      ),
                      if (hasText && onClear != null)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Clear',
                          onPressed: onClear,
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: home.actionLabelColor.withValues(alpha: 0.55),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          DecoratedBox(
            decoration: BoxDecoration(
              color: home.createCardColor.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: home.cardShadowColor.withValues(alpha: 0.22),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              child: trailing ??
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'powered by',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 9,
                          height: 1,
                          color: home.actionLabelColor.withValues(alpha: 0.45),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'GIPHY',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                          height: 1,
                          color: home.linkTextColor,
                        ),
                      ),
                    ],
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Responsive media grid used by Album + Material.
class GalleryMediaGrid extends StatelessWidget {
  const GalleryMediaGrid({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.padding,
    this.onEndReached,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final EdgeInsets? padding;

  /// Called when the user scrolls near the end of the grid.
  final VoidCallback? onEndReached;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = GalleryLayout.gridColumnsForWidth(width);
    final gap = GalleryLayout.gridGapForWidth(width);
    final resolvedPadding = padding ?? GalleryLayout.gridPaddingForWidth(width);

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (onEndReached == null) return false;
        if (notification.metrics.extentAfter < 600) {
          onEndReached!();
        }
        return false;
      },
      child: GridView.builder(
        padding: resolvedPadding,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: gap,
          crossAxisSpacing: gap,
        ),
        itemCount: itemCount,
        itemBuilder: itemBuilder,
      ),
    );
  }
}
/// Duration / badge overlay on a gallery tile.
class GalleryDurationBadge extends StatelessWidget {
  const GalleryDurationBadge({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(GalleryLayout.tileRadius),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Empty / coming-soon state for Material categories.
class GalleryEmptyCategoryState extends StatelessWidget {
  const GalleryEmptyCategoryState({
    super.key,
    required this.category,
  });

  final MaterialCategory category;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final theme = Theme.of(context);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: home.createCardColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: home.cardShadowColor.withValues(alpha: 0.35),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(
                category.icon,
                size: 32,
                color: home.linkTextColor,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              category.label,
              style: home.sectionLabelStyle(theme.textTheme),
            ),
            const SizedBox(height: 8),
            Text(
              'Coming soon — stock packs for this category\nwill appear here.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: home.actionLabelColor.withValues(alpha: 0.7),
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Network GIF / image tile for Material CLIPS.
class GalleryNetworkClipTile extends StatelessWidget {
  const GalleryNetworkClipTile({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final MaterialClipItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(GalleryLayout.tileRadius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: home.createCardColor,
              child: CachedNetworkImage(
                imageUrl: item.thumbnailUrl,
                fit: BoxFit.cover,
                // Decode (animated) frames at tile size, not full GIF size.
                memCacheWidth: 300,
                fadeInDuration: const Duration(milliseconds: 180),
                placeholder: (context, url) => Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: home.linkTextColor.withValues(alpha: 0.5),
                    ),
                  ),
                ),
                errorWidget: (context, url, error) => ColoredBox(
                  color: home.actionVideoColor.withValues(alpha: 0.12),
                  child: Icon(
                    Icons.gif_box_outlined,
                    color: home.linkTextColor.withValues(alpha: 0.55),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 6,
              bottom: 6,
              child: GalleryDurationBadge(label: item.durationLabel),
            ),
            if (item.needsDownload)
              Positioned(
                right: 6,
                bottom: 6,
                child: Icon(
                  Icons.cloud_download_outlined,
                  color: Colors.white.withValues(alpha: 0.92),
                  size: 18,
                  shadows: const [
                    Shadow(color: Colors.black54, blurRadius: 4),
                  ],
                ),
              ),
            if (selected)
              ColoredBox(
                color: home.actionVideoColor.withValues(alpha: 0.35),
                child: Center(
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: home.actionIconColor.withValues(
                      alpha: 0.9,
                    ),
                    child: Icon(
                      Icons.check,
                      color: home.actionVideoColor,
                      size: 22,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
