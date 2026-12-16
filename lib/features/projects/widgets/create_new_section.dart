// CREATE NEW card — Video / Photo / Collage entry points.

import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/utils/adaptive_layout.dart';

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

  /// Opens the photo editor flow.
  final VoidCallback onPhotoTap;

  /// Opens the collage mode picker / editor flow.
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
        SizedBox(height: AdaptiveLayout.s(context, 12)),
        Align(
          alignment: Alignment.center,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: AdaptiveLayout.createCardMaxWidth(context),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: home.createCardColor,
                borderRadius: BorderRadius.circular(
                  AdaptiveLayout.s(context, home.createCardRadius),
                ),
                boxShadow: [
                  BoxShadow(
                    color: home.cardShadowColor,
                    blurRadius: AdaptiveLayout.s(context, 20),
                    offset: Offset(0, AdaptiveLayout.s(context, 8)),
                  ),
                ],
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  vertical: AdaptiveLayout.s(
                    context,
                    AppConstants.defaultPadding,
                  ),
                  horizontal: AdaptiveLayout.s(
                    context,
                    AppConstants.compactPadding,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _CreateActionButton(
                      key: const Key('create_video'),
                      label: 'Video',
                      icon: Icons.movie_creation_outlined,
                      circleColor: home.actionVideoColor,
                      onTap: isBusy ? null : onVideoTap,
                    ),
                    _CreateActionButton(
                      key: const Key('create_photo'),
                      label: 'Photo',
                      icon: Icons.image_outlined,
                      circleColor: home.actionPhotoColor,
                      onTap: isBusy ? null : onPhotoTap,
                    ),
                    _CreateActionButton(
                      key: const Key('create_collage'),
                      label: 'Collage',
                      icon: Icons.dashboard_customize_outlined,
                      circleColor: home.actionCollageColor,
                      onTap: isBusy ? null : onCollageTap,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _CreateActionButton extends StatelessWidget {
  const _CreateActionButton({
    super.key,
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

    final circle = AdaptiveLayout.s(context, home.actionCircleSize);
    final iconSize = AdaptiveLayout.s(context, 32);
    return Material(
      key: key,
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(circle),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: circle,
              height: circle,
              decoration: BoxDecoration(
                color: onTap == null
                    ? circleColor.withValues(alpha: 0.45)
                    : circleColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: circleColor.withValues(alpha: 0.35),
                    blurRadius: AdaptiveLayout.s(context, 12),
                    offset: Offset(0, AdaptiveLayout.s(context, 4)),
                  ),
                ],
              ),
              child: Icon(icon, color: home.actionIconColor, size: iconSize),
            ),
            SizedBox(height: AdaptiveLayout.s(context, 10)),
            Text(
              label,
              style: textTheme.bodyMedium?.copyWith(
                color: home.actionLabelColor,
                fontWeight: FontWeight.w500,
                fontSize: AdaptiveLayout.s(context, 14),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
