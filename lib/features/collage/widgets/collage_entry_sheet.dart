// Collage tap entry — choose Grid / Freestyle / AI Blend / Stitch before
// opening the editor (same shape as the Video entry's New/Draft sheet).

import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/widgets/custom_bottom_sheet.dart';
import '../models/collage_mode.dart';

/// Opens the Collage entry sheet; returns the chosen mode, or null if
/// dismissed.
Future<CollageMode?> showCollageEntrySheet({required BuildContext context}) {
  return showCustomBottomSheet<CollageMode>(
    context: context,
    isScrollControlled: true,
    child: const CollageEntrySheet(),
  );
}

/// Mode chooser shown when Collage is tapped.
class CollageEntrySheet extends StatelessWidget {
  /// Creates the collage entry sheet.
  const CollageEntrySheet({super.key});

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Collage', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppConstants.defaultPadding),
        _ModeOptionCard(
          title: 'Grid',
          subtitle: 'Classic grid layouts',
          icon: Icons.grid_view_rounded,
          accentColor: home.actionCollageColor,
          onTap: () => Navigator.of(context).pop(CollageMode.grid),
        ),
        const SizedBox(height: AppConstants.compactPadding),
        _ModeOptionCard(
          title: 'Freestyle',
          subtitle: 'Drag, resize and rotate photos freely',
          icon: Icons.dashboard_customize_outlined,
          accentColor: home.actionCollageColor,
          onTap: () => Navigator.of(context).pop(CollageMode.freestyle),
        ),
        const SizedBox(height: AppConstants.compactPadding),
        _ModeOptionCard(
          title: 'AI Blend',
          subtitle: 'Merge two photos with a seamless blend',
          icon: Icons.blur_on,
          accentColor: home.actionCollageColor,
          onTap: () => Navigator.of(context).pop(CollageMode.aiBlend),
        ),
        const SizedBox(height: AppConstants.compactPadding),
        _ModeOptionCard(
          title: 'Stitch',
          subtitle: 'Join photos into one long strip',
          icon: Icons.view_agenda_outlined,
          accentColor: home.actionCollageColor,
          onTap: () => Navigator.of(context).pop(CollageMode.stitch),
        ),
      ],
    );
  }
}

class _ModeOptionCard extends StatelessWidget {
  const _ModeOptionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accentColor,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final theme = Theme.of(context);

    return Material(
      color: home.createCardColor,
      borderRadius: BorderRadius.circular(home.createCardRadius),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppConstants.compactPadding),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: home.actionIconColor),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: home.brandTextColor,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: home.actionLabelColor,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: home.linkTextColor),
            ],
          ),
        ),
      ),
    );
  }
}
