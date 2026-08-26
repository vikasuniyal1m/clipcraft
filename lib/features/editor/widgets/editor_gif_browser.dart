// GIF browser — groups, search results, thumbnails, and preview.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/data/gif_catalog.dart';
import '../../projects/models/sticker.dart';

/// Picker for animated GIF stickers.
class EditorGifBrowser extends StatefulWidget {
  const EditorGifBrowser({
    super.key,
    required this.stickers,
    required this.recentlyUsed,
    required this.onStickerSelected,
    this.searchQuery = '',
  });

  final List<Sticker> stickers;
  final List<Sticker> recentlyUsed;
  final ValueChanged<Sticker> onStickerSelected;
  final String searchQuery;

  @override
  State<EditorGifBrowser> createState() => _EditorGifBrowserState();
}

class _EditorGifBrowserState extends State<EditorGifBrowser> {
  GifGroup _group = GifGroup.reactions;
  Sticker? _preview;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final query = widget.searchQuery.trim().toLowerCase();
    final gifs = widget.stickers.where((s) => s.isGif).toList();
    final filtered = query.isEmpty
        ? gifs.where((s) => gifGroupOf(s) == _group).toList()
        : gifs.where((s) {
            return s.name.toLowerCase().contains(query);
          }).toList();
    final recent = widget.recentlyUsed.where((s) => s.isGif).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (query.isEmpty)
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: GifGroup.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final group = GifGroup.values[index];
                final selected = group == _group;
                return ChoiceChip(
                  label: Text(gifGroupLabel(group)),
                  selected: selected,
                  onSelected: (_) => setState(() {
                    _group = group;
                    _preview = null;
                  }),
                  selectedColor: home.linkTextColor.withValues(alpha: 0.2),
                  labelStyle: TextStyle(
                    color: selected ? home.linkTextColor : home.actionLabelColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  side: BorderSide(
                    color: selected
                        ? home.linkTextColor
                        : home.cardShadowColor.withValues(alpha: 0.4),
                  ),
                  backgroundColor: home.cardShadowColor.withValues(alpha: 0.12),
                );
              },
            ),
          ),
        if (_preview != null) ...[
          const SizedBox(height: 8),
          _GifPreviewCard(
            sticker: _preview!,
            onAdd: () => widget.onStickerSelected(_preview!),
            onClose: () => setState(() => _preview = null),
          ),
        ],
        // Hide recent row while preview is open to avoid Column overflow in short docks.
        if (recent.isNotEmpty && query.isEmpty && _preview == null) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'Recently used',
              style: TextStyle(
                color: home.brandTextColor,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: recent.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                return _GifThumb(
                  sticker: recent[index],
                  selected: _preview?.id == recent[index].id,
                  onTap: () => setState(() => _preview = recent[index]),
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 8),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    'No GIFs found',
                    style: TextStyle(color: home.actionLabelColor),
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final sticker = filtered[index];
                    return _GifThumb(
                      sticker: sticker,
                      selected: _preview?.id == sticker.id,
                      onTap: () => setState(() => _preview = sticker),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _GifPreviewCard extends StatelessWidget {
  const _GifPreviewCard({
    required this.sticker,
    required this.onAdd,
    required this.onClose,
  });

  final Sticker sticker;
  final VoidCallback onAdd;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: home.cardShadowColor.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  sticker.source,
                  width: 72,
                  height: 72,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(Icons.gif_box, size: 40),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sticker.name,
                      style: TextStyle(
                        color: home.brandTextColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Animated GIF',
                      style: TextStyle(
                        color: home.actionLabelColor,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(onPressed: onAdd, child: const Text('Add')),
              IconButton(
                onPressed: onClose,
                icon: const Icon(Icons.close, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GifThumb extends StatelessWidget {
  const _GifThumb({
    required this.sticker,
    required this.onTap,
    this.selected = false,
  });

  final Sticker sticker;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return SizedBox(
      width: 64,
      height: 64,
      child: GestureDetector(
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? home.linkTextColor : Colors.transparent,
              width: 2,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.network(
                  sticker.thumbnail,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => ColoredBox(
                    color: home.cardShadowColor.withValues(alpha: 0.2),
                    child: const Icon(Icons.gif_box_rounded),
                  ),
                ),
                const Positioned(
                  right: 4,
                  bottom: 4,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Color(0xFFEC4899),
                      borderRadius: BorderRadius.all(Radius.circular(4)),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      child: Text(
                        'GIF',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 8,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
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
