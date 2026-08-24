// Label + trailing icon row for draft action menus (word first, icon second).

import 'package:flutter/material.dart';

/// Menu row with [label] on the left and [icon] on the right.
class DraftMenuRow extends StatelessWidget {
  /// Creates a draft menu row.
  const DraftMenuRow({
    super.key,
    required this.label,
    required this.icon,
    this.labelColor,
    this.iconColor,
    this.backgroundColor,
  });

  final String label;
  final IconData icon;
  final Color? labelColor;
  final Color? iconColor;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: labelColor,
              ),
            ),
          ),
          Icon(icon, size: 20, color: iconColor),
        ],
      ),
    );

    if (backgroundColor == null) return content;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: content,
    );
  }
}

/// Shows Rename / Copy / Delete menu for a draft tile.
Future<String?> showDraftActionsMenu({
  required BuildContext context,
  required RelativeRect position,
}) {
  return showMenu<String>(
    context: context,
    position: position,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    items: const [
      PopupMenuItem<String>(
        value: 'rename',
        child: DraftMenuRow(
          label: 'Rename',
          icon: Icons.drive_file_rename_outline,
        ),
      ),
      PopupMenuItem<String>(
        value: 'copy',
        child: DraftMenuRow(
          label: 'Copy',
          icon: Icons.copy_outlined,
        ),
      ),
      PopupMenuItem<String>(
        value: 'delete',
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: DraftMenuRow(
          label: 'Delete',
          icon: Icons.delete_outline,
          labelColor: Color(0xFFC62828),
          iconColor: Color(0xFFC62828),
          backgroundColor: Color(0xFFFFEBEE),
        ),
      ),
    ],
  );
}
