// Shared tool-panel action tile (+ badge) — reuse across Audio / future tools.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';

/// Compact icon + label tile with optional corner “+” badge (InShot-style).
class EditorToolActionTile extends StatelessWidget {
  const EditorToolActionTile({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.showAddBadge = true,
    this.iconSize = 44,
    this.selected = false,
    this.enabled = true,
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool showAddBadge;
  final double iconSize;
  final bool selected;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final accent = home.linkTextColor;
    final tileColor = selected ? accent : color;
    final fill = selected
        ? accent.withValues(alpha: 0.16)
        : home.createCardColor;
    final borderColor = selected
        ? accent.withValues(alpha: 0.85)
        : color.withValues(alpha: 0.35);

    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(14),
        splashColor: accent.withValues(alpha: 0.16),
        highlightColor: accent.withValues(alpha: 0.08),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Panels squeeze these tiles on short screens. Shrink the icon
                // to whatever is left after the label rather than overflowing.
                const gap = 6.0;
                final labelHeight = _labelHeight(context, constraints.maxWidth);
                var box = iconSize;
                if (constraints.maxHeight.isFinite) {
                  final room = constraints.maxHeight - labelHeight - gap;
                  if (room < box) box = room;
                }
                if (box < 20) box = 20;

                return Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: box,
                      height: box,
                      decoration: BoxDecoration(
                        color: fill,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: borderColor),
                        boxShadow: [
                          BoxShadow(
                            color: home.cardShadowColor.withValues(alpha: 0.28),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Icon(
                        icon,
                        color: tileColor,
                        size: box * 0.55,
                      ),
                    ),
                    if (showAddBadge)
                      Positioned(
                        top: -3,
                        right: -3,
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: tileColor,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: home.createCardColor,
                              width: 1.5,
                            ),
                          ),
                          child: Icon(
                            Icons.add_rounded,
                            size: 11,
                            color: home.actionIconColor,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: gap),
                Text(
                  label,
                  maxLines: _maxLabelLines,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: _labelStyle(
                    color: selected ? accent : home.actionLabelColor,
                    selected: selected,
                  ),
                ),
              ],
                );
              },
            ),
          ),
        ),
      ),
      ),
    );
  }

  static const int _maxLabelLines = 2;

  TextStyle _labelStyle({required Color color, required bool selected}) {
    return TextStyle(
      color: color,
      fontSize: 11,
      height: 1.15,
      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
    );
  }

  /// Height the label will actually take at [maxWidth], including wrapping,
  /// so the icon can claim whatever vertical space is left.
  double _labelHeight(BuildContext context, double maxWidth) {
    final painter = TextPainter(
      text: TextSpan(
        text: label,
        style: _labelStyle(color: const Color(0xFF000000), selected: selected),
      ),
      maxLines: _maxLabelLines,
      textAlign: TextAlign.center,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: maxWidth.isFinite ? maxWidth : double.infinity);
    return painter.height;
  }
}
