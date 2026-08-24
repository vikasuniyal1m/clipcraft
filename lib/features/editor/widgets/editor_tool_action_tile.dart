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
  });

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool showAddBadge;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: iconSize,
                  height: iconSize,
                  decoration: BoxDecoration(
                    color: home.createCardColor,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: color.withValues(alpha: 0.35),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: home.cardShadowColor.withValues(alpha: 0.28),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: Icon(icon, color: color, size: iconSize * 0.55),
                ),
                if (showAddBadge)
                  Positioned(
                    top: -3,
                    right: -3,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: color,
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
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
