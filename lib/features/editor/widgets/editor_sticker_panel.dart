// Sticker panel UI shell — Categories, search, grid, states.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lottie/lottie.dart';

import '../../../core/api/api_result.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/sticker.dart' as sticker_model;
import '../../projects/providers/projects_provider.dart';
import '../providers/editor_action_provider.dart';
import 'editor_emoji_browser.dart';
import 'editor_gif_browser.dart';
import 'editor_tool_panel_shell.dart';

/// Sticker panel state for UI display.
enum StickerPanelState {
  loading,
  loaded,
  empty,
  error,
}

/// Inline Sticker chrome under the preview (reuses [EditorToolPanelShell]).
class EditorStickerPanel extends ConsumerStatefulWidget {
  const EditorStickerPanel({
    super.key,
    required this.onConfirm,
    required this.onStickerSelected,
    this.initialCategory = sticker_model.StickerCategory.trending,
  });

  final VoidCallback onConfirm;
  final ValueChanged<String> onStickerSelected;
  final sticker_model.StickerCategory initialCategory;

  @override
  ConsumerState<EditorStickerPanel> createState() => _EditorStickerPanelState();
}

class _EditorStickerPanelState extends ConsumerState<EditorStickerPanel>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  sticker_model.StickerCategory _selectedCategory = sticker_model.StickerCategory.trending;
  StickerPanelState _panelState = StickerPanelState.loaded;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory;
    _tabController = TabController(
      length: sticker_model.StickerCategory.values.length,
      vsync: this,
      initialIndex: sticker_model.StickerCategory.values.indexOf(_selectedCategory),
    );
    _tabController.addListener(_onTabChanged);
    // Defer provider writes — Riverpod forbids mutating during initState/build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadStickers();
    });
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    setState(() {
      _selectedCategory = sticker_model.StickerCategory.values[_tabController.index];
      _panelState = StickerPanelState.loaded;
    });
    // Tab listener can fire during build; defer provider mutation.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _loadStickersByCategory();
    });
  }

  void _onSearchChanged(String value) {
    if (value.isEmpty) {
      _loadStickers();
    } else {
      _searchStickers(value);
    }
  }

  Future<void> _loadStickers() async {
    setState(() => _panelState = StickerPanelState.loading);
    if (_selectedCategory == sticker_model.StickerCategory.trending) {
      await ref.read(stickersProvider.notifier).refresh();
    } else {
      await ref.read(stickersProvider.notifier).loadByCategory(_selectedCategory);
    }
    if (!mounted) return;
    setState(() => _panelState = StickerPanelState.loaded);
  }

  Future<void> _loadStickersByCategory() async {
    setState(() => _panelState = StickerPanelState.loading);
    await ref.read(stickersProvider.notifier).loadByCategory(_selectedCategory);
    setState(() => _panelState = StickerPanelState.loaded);
  }

  Future<void> _searchStickers(String query) async {
    setState(() => _panelState = StickerPanelState.loading);
    await ref.read(stickersProvider.notifier).search(query);
    setState(() => _panelState = StickerPanelState.loaded);
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return EditorToolPanelShell(
      title: 'Sticker',
      onConfirm: widget.onConfirm,
      // Fill the dock — never force a fixed 360px that overflows.
      height: null,
      child: Column(
        children: [
          // Category tabs
          _buildCategoryTabs(home),
          const SizedBox(height: 12),
          // Search field
          _buildSearchField(home),
          const SizedBox(height: 12),
          // Content area
          Expanded(
            child: _buildContent(home),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryTabs(EditorHomeTheme home) {
    return SizedBox(
      height: 40,
      child: TabBar(
        controller: _tabController,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        padding: EdgeInsets.zero,
        labelPadding: const EdgeInsets.symmetric(horizontal: 12),
        indicatorSize: TabBarIndicatorSize.label,
        indicatorColor: home.linkTextColor,
        labelColor: home.linkTextColor,
        unselectedLabelColor: home.actionLabelColor,
        labelStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          height: 1.1,
        ),
        unselectedLabelStyle: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          height: 1.1,
        ),
        tabs: sticker_model.StickerCategory.values.map((category) {
          return Tab(
            height: 36,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(_getCategoryIcon(category), size: 16),
                const SizedBox(width: 6),
                Text(_getCategoryLabel(category)),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildSearchField(EditorHomeTheme home) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: TextField(
        controller: _searchController,
        focusNode: _searchFocus,
        onChanged: _onSearchChanged,
        style: TextStyle(
          color: home.brandTextColor,
          fontSize: 14,
        ),
        decoration: InputDecoration(
          hintText: 'Search stickers...',
          hintStyle: TextStyle(
            color: home.actionLabelColor.withValues(alpha: 0.6),
            fontSize: 14,
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: home.actionLabelColor,
            size: 20,
          ),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: Icon(
                    Icons.clear_rounded,
                    color: home.actionLabelColor,
                    size: 18,
                  ),
                  onPressed: () {
                    _searchController.clear();
                    _onSearchChanged('');
                  },
                )
              : null,
          filled: true,
          fillColor: home.cardShadowColor.withValues(alpha: 0.15),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide(
              color: home.linkTextColor.withValues(alpha: 0.5),
              width: 1,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(EditorHomeTheme home) {
    switch (_panelState) {
      case StickerPanelState.loading:
        return _buildLoadingState(home);
      case StickerPanelState.loaded:
        return _buildLoadedState(home);
      case StickerPanelState.empty:
        return _buildEmptyState(home);
      case StickerPanelState.error:
        return _buildErrorState(home);
    }
  }

  Widget _buildLoadingState(EditorHomeTheme home) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(
            color: home.linkTextColor,
            strokeWidth: 3,
          ),
          const SizedBox(height: 16),
          Text(
            'Loading stickers...',
            style: TextStyle(
              color: home.actionLabelColor,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadedState(EditorHomeTheme home) {
    final stickersAsync = ref.watch(stickersProvider);
    final recentlyUsedAsync = ref.watch(recentlyUsedStickersProvider);

    return stickersAsync.when(
      loading: () => _buildLoadingState(home),
      error: (error, stack) => _buildErrorState(home),
      data: (stickers) {
        if (_selectedCategory == sticker_model.StickerCategory.gif) {
          return recentlyUsedAsync.when(
            loading: () => _buildLoadingState(home),
            error: (_, _) => EditorGifBrowser(
              stickers: stickers,
              recentlyUsed: const [],
              onStickerSelected: _selectCatalogSticker,
              searchQuery: _searchController.text,
            ),
            data: (recentStickers) => EditorGifBrowser(
              stickers: stickers,
              recentlyUsed: recentStickers,
              onStickerSelected: _selectCatalogSticker,
              searchQuery: _searchController.text,
            ),
          );
        }

        if (_selectedCategory == sticker_model.StickerCategory.emoji) {
          return recentlyUsedAsync.when(
            loading: () => _buildLoadingState(home),
            error: (_, _) => EditorEmojiBrowser(
              stickers: stickers,
              recentlyUsed: const [],
              onStickerSelected: _selectCatalogSticker,
            ),
            data: (recentStickers) => EditorEmojiBrowser(
              stickers: stickers,
              recentlyUsed: recentStickers,
              onStickerSelected: _selectCatalogSticker,
            ),
          );
        }

        if (_selectedCategory == sticker_model.StickerCategory.myStickers) {
          return _buildMyStickersSection(home, stickers);
        }

        if (stickers.isEmpty) {
          return _buildEmptyState(home);
        }

        return Column(
          children: [
            // Recently used section
            recentlyUsedAsync.when(
              loading: () => const SizedBox.shrink(),
              error: (error, stack) => const SizedBox.shrink(),
              data: (recentStickers) {
                if (recentStickers.isEmpty) return const SizedBox.shrink();
                return _buildRecentlyUsedSection(home, recentStickers);
              },
            ),
            const SizedBox(height: 12),
            // Sticker grid
            Expanded(
              child: _buildStickerGrid(home, stickers),
            ),
          ],
        );
      },
    );
  }

  Widget _buildRecentlyUsedSection(EditorHomeTheme home, List<sticker_model.Sticker> stickers) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'Recently Used',
            style: TextStyle(
              color: home.brandTextColor,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 80,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: stickers.length,
            itemBuilder: (context, index) {
              return _buildStickerItem(home, stickers[index], isRecent: true);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildMyStickersSection(EditorHomeTheme home, List<sticker_model.Sticker> stickers) {
    return Column(
      children: [
        // Import button
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: GestureDetector(
            onTap: () => _importCustomSticker(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: home.linkTextColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: home.linkTextColor.withValues(alpha: 0.3),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.add_photo_alternate_rounded,
                    color: home.linkTextColor,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Import Sticker',
                    style: TextStyle(
                      color: home.linkTextColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Sticker grid
        if (stickers.isEmpty)
          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.upload_file_rounded,
                    color: home.actionLabelColor.withValues(alpha: 0.5),
                    size: 48,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'No custom stickers yet',
                    style: TextStyle(
                      color: home.actionLabelColor,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Tap Import to add your first sticker',
                    style: TextStyle(
                      color: home.actionLabelColor.withValues(alpha: 0.6),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          Expanded(
            child: _buildStickerGrid(home, stickers),
          ),
      ],
    );
  }

  Future<void> _importCustomSticker() async {
    final result = await ref.read(editorActionProvider.notifier).importCustomSticker(
      context: context,
    );

    if (!mounted) return;
    switch (result) {
      case Success(:final data):
        await ref
            .read(stickersProvider.notifier)
            .loadByCategory(sticker_model.StickerCategory.myStickers);
        widget.onStickerSelected(data);
        break;
      case Failure(:final message, :final code):
        if (code == 'CANCELLED') return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
    }
  }

  Widget _buildStickerGrid(EditorHomeTheme home, List<sticker_model.Sticker> stickers) {
    return GridView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1,
      ),
      itemCount: stickers.length,
      itemBuilder: (context, index) {
        return _buildStickerItem(home, stickers[index]);
      },
    );
  }

  void _selectCatalogSticker(sticker_model.Sticker sticker) {
    widget.onStickerSelected(sticker.id);
    ref.read(recentlyUsedStickersProvider.notifier).addToRecentlyUsed(sticker.id);
  }

  Widget _buildStickerItem(EditorHomeTheme home, sticker_model.Sticker sticker, {bool isRecent = false}) {
    return GestureDetector(
      onTap: () => _selectCatalogSticker(sticker),
      child: Container(
        decoration: BoxDecoration(
          color: home.cardShadowColor.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: home.cardShadowColor.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (sticker.isAnimated && !sticker.isLottie)
              Positioned(
                top: 4,
                right: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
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
            Center(
              child: sticker.isEmoji
                  ? Text(
                      sticker.source,
                      style: TextStyle(fontSize: isRecent ? 28 : 32),
                    )
                  : sticker.isLottie
                      ? Lottie.asset(
                          sticker.source,
                          width: isRecent ? 40.0 : 48.0,
                          height: isRecent ? 40.0 : 48.0,
                          fit: BoxFit.contain,
                          repeat: true,
                          errorBuilder: (_, _, _) => Icon(
                            Icons.animation_rounded,
                            size: isRecent ? 32.0 : 40.0,
                          ),
                        )
                      : sticker.isGif
                          ? _NetworkOrFileThumb(
                              source: sticker.thumbnail.isNotEmpty
                                  ? sticker.thumbnail
                                  : sticker.source,
                              size: isRecent ? 40.0 : 48.0,
                              fallbackIcon: Icons.gif_box_rounded,
                            )
                          : _isCustomSticker(sticker)
                              ? _CustomStickerImage(
                                  sticker: sticker,
                                  size: isRecent ? 32.0 : 40.0,
                                )
                              : _NetworkOrFileThumb(
                                  source: sticker.thumbnail.isNotEmpty
                                      ? sticker.thumbnail
                                      : sticker.source,
                                  size: isRecent ? 32.0 : 40.0,
                                  fallbackIcon: _getCategoryIcon(sticker.category),
                                ),
            ),
          ],
        ),
      ),
    );
  }

  bool _isCustomSticker(sticker_model.Sticker sticker) {
    return sticker.category == sticker_model.StickerCategory.myStickers ||
           sticker.id.startsWith('custom_');
  }

  Widget _buildEmptyState(EditorHomeTheme home) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.sentiment_dissatisfied_rounded,
            color: home.actionLabelColor.withValues(alpha: 0.5),
            size: 48,
          ),
          const SizedBox(height: 16),
          Text(
            'No stickers found',
            style: TextStyle(
              color: home.actionLabelColor,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Try a different search term',
            style: TextStyle(
              color: home.actionLabelColor.withValues(alpha: 0.6),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(EditorHomeTheme home) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: Color(0xFFEF4444),
            size: 48,
          ),
          const SizedBox(height: 16),
          Text(
            'Failed to load stickers',
            style: TextStyle(
              color: home.actionLabelColor,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Please check your connection and try again',
            style: TextStyle(
              color: home.actionLabelColor.withValues(alpha: 0.6),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () {
              setState(() => _panelState = StickerPanelState.loading);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: home.linkTextColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(
                horizontal: 24,
                vertical: 12,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text(
              'Retry',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getCategoryLabel(sticker_model.StickerCategory category) {
    switch (category) {
      case sticker_model.StickerCategory.trending:
        return 'Trending';
      case sticker_model.StickerCategory.funny:
        return 'Funny';
      case sticker_model.StickerCategory.love:
        return 'Love';
      case sticker_model.StickerCategory.celebration:
        return 'Celebration';
      case sticker_model.StickerCategory.reaction:
        return 'Reaction';
      case sticker_model.StickerCategory.emoji:
        return 'Emoji';
      case sticker_model.StickerCategory.gif:
        return 'GIF';
      case sticker_model.StickerCategory.arrows:
        return 'Arrows';
      case sticker_model.StickerCategory.shapes:
        return 'Shapes';
      case sticker_model.StickerCategory.seasonal:
        return 'Seasonal';
      case sticker_model.StickerCategory.myStickers:
        return 'My Stickers';
      case sticker_model.StickerCategory.lottie:
        return 'Animated';
    }
  }

  IconData _getCategoryIcon(sticker_model.StickerCategory category) {
    switch (category) {
      case sticker_model.StickerCategory.trending:
        return Icons.trending_up_rounded;
      case sticker_model.StickerCategory.funny:
        return Icons.sentiment_very_satisfied_rounded;
      case sticker_model.StickerCategory.love:
        return Icons.favorite_rounded;
      case sticker_model.StickerCategory.celebration:
        return Icons.celebration_rounded;
      case sticker_model.StickerCategory.reaction:
        return Icons.sentiment_satisfied_alt_rounded;
      case sticker_model.StickerCategory.emoji:
        return Icons.emoji_emotions_rounded;
      case sticker_model.StickerCategory.gif:
        return Icons.gif_box_rounded;
      case sticker_model.StickerCategory.arrows:
        return Icons.arrow_forward_rounded;
      case sticker_model.StickerCategory.shapes:
        return Icons.category_rounded;
      case sticker_model.StickerCategory.seasonal:
        return Icons.ac_unit_rounded;
      case sticker_model.StickerCategory.myStickers:
        return Icons.upload_file_rounded;
      case sticker_model.StickerCategory.lottie:
        return Icons.animation_rounded;
    }
  }
}

class _CustomStickerImage extends StatelessWidget {
  const _CustomStickerImage({
    required this.sticker,
    required this.size,
  });

  final sticker_model.Sticker sticker;
  final double size;

  @override
  Widget build(BuildContext context) {
    return _NetworkOrFileThumb(
      source: sticker.source,
      size: size,
      fallbackIcon: Icons.broken_image_rounded,
    );
  }
}

class _NetworkOrFileThumb extends StatelessWidget {
  const _NetworkOrFileThumb({
    required this.source,
    required this.size,
    required this.fallbackIcon,
  });

  final String source;
  final double size;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final path = source.trim();
    if (path.isEmpty) {
      return Icon(fallbackIcon, color: home.actionLabelColor, size: size * 0.7);
    }
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return Image.network(
        path,
        width: size,
        height: size,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Icon(
          fallbackIcon,
          color: home.actionLabelColor,
          size: size * 0.7,
        ),
      );
    }
    if (path.startsWith('assets/')) {
      return Image.asset(
        path,
        width: size,
        height: size,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => Icon(
          fallbackIcon,
          color: home.actionLabelColor,
          size: size * 0.7,
        ),
      );
    }
    final file = File(path);
    if (file.existsSync()) {
      return Image.file(
        file,
        width: size,
        height: size,
        fit: BoxFit.contain,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => Icon(
          fallbackIcon,
          color: home.actionLabelColor,
          size: size * 0.7,
        ),
      );
    }
    return Icon(fallbackIcon, color: home.actionLabelColor, size: size * 0.7);
  }
}