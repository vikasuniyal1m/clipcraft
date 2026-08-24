// CREATE NEW card — Video / Photo / Collage entry points.

import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/editor_home_theme.dart';

/// Primary create actions on the editor home screen.
class CreateNewSection extends StatelessWidget {
  /// Creates the section.
  const CreateNewSection({
    super.key,
    required this.onVideoTap,
    required this.onPhotoTap,
    required this.onCollageTap,
    this.isBusy = false,
  });

  /// Opens the video project flow.
  final VoidCallback onVideoTap;

  /// Photo flow (placeholder).
  final VoidCallback onPhotoTap;

  /// Collage flow (placeholder).
  final VoidCallback onCollageTap;

  /// Disables taps while a project action runs.
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'CREATE NEW',
          style: home.sectionLabelStyle(textTheme),
        ),
        const SizedBox(height: 12),
        DecoratedBox(
          decoration: BoxDecoration(
            color: home.createCardColor,
            borderRadius: BorderRadius.circular(home.createCardRadius),
            boxShadow: [
              BoxShadow(
                color: home.cardShadowColor,
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: AppConstants.defaultPadding,
              horizontal: AppConstants.compactPadding,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _CreateActionButton(
                  label: 'Video',
                  icon: Icons.movie_creation_outlined,
                  circleColor: home.actionVideoColor,
                  onTap: isBusy ? null : onVideoTap,
                ),
                _CreateActionButton(
                  label: 'Photo',
                  icon: Icons.image_outlined,
                  circleColor: home.actionPhotoColor,
                  onTap: isBusy ? null : onPhotoTap,
                ),
                _CreateActionButton(
                  label: 'Collage',
                  icon: Icons.dashboard_customize_outlined,
                  circleColor: home.actionCollageColor,
                  onTap: isBusy ? null : onCollageTap,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CreateActionButton extends StatelessWidget {
  const _CreateActionButton({
    required this.label,
    required this.icon,
    required this.circleColor,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color circleColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final textTheme = Theme.of(context).textTheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(home.actionCircleSize),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: home.actionCircleSize,
              height: home.actionCircleSize,
              decoration: BoxDecoration(
                color: onTap == null
                    ? circleColor.withValues(alpha: 0.45)
                    : circleColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: circleColor.withValues(alpha: 0.35),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(icon, color: home.actionIconColor, size: 32),
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: textTheme.bodyMedium?.copyWith(
                color: home.actionLabelColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
