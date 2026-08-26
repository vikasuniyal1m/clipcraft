// Emoji browser — groups, recently used, and a glyph grid.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/data/emoji_catalog.dart';
import '../../projects/models/sticker.dart';

/// Picker for unicode emoji stickers.
class EditorEmojiBrowser extends StatefulWidget {
  const EditorEmojiBrowser({
    super.key,
    required this.stickers,
    required this.recentlyUsed,
    required this.onStickerSelected,
  });

  final List<Sticker> stickers;
  final List<Sticker> recentlyUsed;
  final ValueChanged<Sticker> onStickerSelected;

  @override
  State<EditorEmojiBrowser> createState() => _EditorEmojiBrowserState();
}

class _EditorEmojiBrowserState extends State<EditorEmojiBrowser> {
  EmojiGroup _group = EmojiGroup.smileys;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final recent = widget.recentlyUsed.where((s) => s.isEmoji).toList();
    final grouped = widget.stickers
        .where((s) => s.isEmoji && emojiGroupOf(s) == _group)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            itemCount: EmojiGroup.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final group = EmojiGroup.values[index];
              final selected = group == _group;
              return ChoiceChip(
                label: Text(emojiGroupLabel(group)),
                selected: selected,
                onSelected: (_) => setState(() => _group = group),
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
        if (recent.isNotEmpty) ...[
          const SizedBox(height: 10),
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
            height: 52,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: recent.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                return _EmojiCell(
                  sticker: recent[index],
                  onTap: () => widget.onStickerSelected(recent[index]),
                );
              },
            ),
          ),
        ],
        const SizedBox(height: 8),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 6,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: grouped.length,
            itemBuilder: (context, index) {
              final sticker = grouped[index];
              return _EmojiCell(
                sticker: sticker,
                onTap: () => widget.onStickerSelected(sticker),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _EmojiCell extends StatelessWidget {
  const _EmojiCell({
    required this.sticker,
    required this.onTap,
  });

  final Sticker sticker;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return GestureDetector(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: home.cardShadowColor.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(
          child: Text(
            sticker.source,
            style: const TextStyle(fontSize: 26),
          ),
        ),
      ),
    );
  }
}
