// Text animation panel UI for selecting in/out/loop animations.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/editor_home_theme.dart';
import 'editor_tool_panel_shell.dart';

/// Text animation types.
enum TextAnimationType {
  none,
  fade,
  slideUp,
  slideDown,
  slideLeft,
  slideRight,
  zoom,
  pop,
  pulse,
  bounce,
  shake,
}

/// Available in animations.
const inAnimations = [
  TextAnimationType.none,
  TextAnimationType.fade,
  TextAnimationType.slideUp,
  TextAnimationType.slideDown,
  TextAnimationType.slideLeft,
  TextAnimationType.slideRight,
  TextAnimationType.zoom,
  TextAnimationType.pop,
];

/// Available out animations.
const outAnimations = [
  TextAnimationType.none,
  TextAnimationType.fade,
  TextAnimationType.slideUp,
  TextAnimationType.slideDown,
  TextAnimationType.slideLeft,
  TextAnimationType.slideRight,
  TextAnimationType.zoom,
];

/// Available loop/emphasis animations.
const loopAnimations = [
  TextAnimationType.none,
  TextAnimationType.pulse,
  TextAnimationType.bounce,
  TextAnimationType.shake,
];

/// Extension to convert enum to string.
extension TextAnimationTypeExtension on TextAnimationType {
  String get value {
    switch (this) {
      case TextAnimationType.none:
        return 'none';
      case TextAnimationType.fade:
        return 'fade';
      case TextAnimationType.slideUp:
        return 'slideUp';
      case TextAnimationType.slideDown:
        return 'slideDown';
      case TextAnimationType.slideLeft:
        return 'slideLeft';
      case TextAnimationType.slideRight:
        return 'slideRight';
      case TextAnimationType.zoom:
        return 'zoom';
      case TextAnimationType.pop:
        return 'pop';
      case TextAnimationType.pulse:
        return 'pulse';
      case TextAnimationType.bounce:
        return 'bounce';
      case TextAnimationType.shake:
        return 'shake';
    }
  }

  String get label {
    switch (this) {
      case TextAnimationType.none:
        return 'None';
      case TextAnimationType.fade:
        return 'Fade';
      case TextAnimationType.slideUp:
        return 'Slide Up';
      case TextAnimationType.slideDown:
        return 'Slide Down';
      case TextAnimationType.slideLeft:
        return 'Slide Left';
      case TextAnimationType.slideRight:
        return 'Slide Right';
      case TextAnimationType.zoom:
        return 'Zoom';
      case TextAnimationType.pop:
        return 'Pop';
      case TextAnimationType.pulse:
        return 'Pulse';
      case TextAnimationType.bounce:
        return 'Bounce';
      case TextAnimationType.shake:
        return 'Shake';
    }
  }

  IconData get icon {
    switch (this) {
      case TextAnimationType.none:
        return Icons.block;
      case TextAnimationType.fade:
        return Icons.opacity;
      case TextAnimationType.slideUp:
        return Icons.arrow_upward;
      case TextAnimationType.slideDown:
        return Icons.arrow_downward;
      case TextAnimationType.slideLeft:
        return Icons.arrow_back;
      case TextAnimationType.slideRight:
        return Icons.arrow_forward;
      case TextAnimationType.zoom:
        return Icons.zoom_in;
      case TextAnimationType.pop:
        return Icons.star;
      case TextAnimationType.pulse:
        return Icons.favorite;
      case TextAnimationType.bounce:
        return Icons.sports_baseball;
      case TextAnimationType.shake:
        return Icons.vibration;
    }
  }

  static TextAnimationType fromValue(String value) {
    switch (value) {
      case 'none':
        return TextAnimationType.none;
      case 'fade':
        return TextAnimationType.fade;
      case 'slideUp':
        return TextAnimationType.slideUp;
      case 'slideDown':
        return TextAnimationType.slideDown;
      case 'slideLeft':
        return TextAnimationType.slideLeft;
      case 'slideRight':
        return TextAnimationType.slideRight;
      case 'zoom':
        return TextAnimationType.zoom;
      case 'pop':
        return TextAnimationType.pop;
      case 'pulse':
        return TextAnimationType.pulse;
      case 'bounce':
        return TextAnimationType.bounce;
      case 'shake':
        return TextAnimationType.shake;
      default:
        return TextAnimationType.none;
    }
  }
}

/// Text animation panel widget.
class EditorTextAnimationPanel extends ConsumerWidget {
  const EditorTextAnimationPanel({
    super.key,
    required this.onConfirm,
    required this.onBack,
    required this.onInAnimationChange,
    required this.onInDurationChange,
    required this.onOutAnimationChange,
    required this.onOutDurationChange,
    required this.onLoopAnimationChange,
    required this.onLoopDurationChange,
    this.title = 'Text Animation',
    this.inAnimation = 'none',
    this.inAnimationDurationMs = 500,
    this.outAnimation = 'none',
    this.outAnimationDurationMs = 500,
    this.loopAnimation = 'none',
    this.loopAnimationDurationMs = 1000,
  });

  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<String> onInAnimationChange;
  final ValueChanged<int> onInDurationChange;
  final ValueChanged<String> onOutAnimationChange;
  final ValueChanged<int> onOutDurationChange;
  final ValueChanged<String> onLoopAnimationChange;
  final ValueChanged<int> onLoopDurationChange;

  final String title;
  final String inAnimation;
  final int inAnimationDurationMs;
  final String outAnimation;
  final int outAnimationDurationMs;
  final String loopAnimation;
  final int loopAnimationDurationMs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final home = context.editorHomeTheme;

    return EditorToolPanelShell(
      title: title,
      onBack: onBack,
      onConfirm: onConfirm,
      height: 380,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Tap an effect to preview above. ✓ saves. None clears all.',
              style: TextStyle(
                color: home.actionLabelColor,
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 10),
            _AnimationSection(
              title: 'IN ANIMATION',
              animations: inAnimations,
              selectedAnimation:
                  TextAnimationTypeExtension.fromValue(inAnimation),
              durationMs: inAnimationDurationMs,
              onAnimationChange: (type) => onInAnimationChange(type.value),
              onDurationChange: onInDurationChange,
              home: home,
            ),
            const SizedBox(height: 16),
            _AnimationSection(
              title: 'OUT ANIMATION',
              animations: outAnimations,
              selectedAnimation:
                  TextAnimationTypeExtension.fromValue(outAnimation),
              durationMs: outAnimationDurationMs,
              onAnimationChange: (type) => onOutAnimationChange(type.value),
              onDurationChange: onOutDurationChange,
              home: home,
            ),
            const SizedBox(height: 16),
            _AnimationSection(
              title: 'LOOP / EMPHASIS',
              animations: loopAnimations,
              selectedAnimation:
                  TextAnimationTypeExtension.fromValue(loopAnimation),
              durationMs: loopAnimationDurationMs,
              onAnimationChange: (type) => onLoopAnimationChange(type.value),
              onDurationChange: onLoopDurationChange,
              home: home,
            ),
          ],
        ),
      ),
    );
  }
}

class _AnimationSection extends StatelessWidget {
  const _AnimationSection({
    required this.title,
    required this.animations,
    required this.selectedAnimation,
    required this.durationMs,
    required this.onAnimationChange,
    required this.onDurationChange,
    required this.home,
  });

  final String title;
  final List<TextAnimationType> animations;
  final TextAnimationType selectedAnimation;
  final int durationMs;
  final ValueChanged<TextAnimationType> onAnimationChange;
  final ValueChanged<int> onDurationChange;
  final EditorHomeTheme home;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: home.brandTextColor,
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: animations.map((animation) {
            final isSelected = animation == selectedAnimation;
            return _AnimationChip(
              label: animation.label,
              icon: animation.icon,
              isSelected: isSelected,
              onTap: () => onAnimationChange(animation),
              home: home,
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        _DurationSlider(
          durationMs: durationMs,
          onChanged: onDurationChange,
          home: home,
        ),
      ],
    );
  }
}

class _AnimationChip extends StatelessWidget {
  const _AnimationChip({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
    required this.home,
  });

  final String label;
  final IconData icon;
  final bool isSelected;
  final VoidCallback onTap;
  final EditorHomeTheme home;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? home.linkTextColor : home.createCardColor,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? home.linkTextColor : home.cardShadowColor.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? Colors.white : home.actionLabelColor,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isSelected ? Colors.white : home.actionLabelColor,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DurationSlider extends StatelessWidget {
  const _DurationSlider({
    required this.durationMs,
    required this.onChanged,
    required this.home,
  });

  final int durationMs;
  final ValueChanged<int> onChanged;
  final EditorHomeTheme home;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Duration',
              style: TextStyle(
                color: home.actionLabelColor,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
            Text(
              '${durationMs}ms',
              style: TextStyle(
                color: home.brandTextColor,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 4,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            activeTrackColor: home.linkTextColor,
            inactiveTrackColor: home.cardShadowColor.withValues(alpha: 0.3),
            thumbColor: home.linkTextColor,
            overlayColor: home.linkTextColor.withValues(alpha: 0.2),
          ),
          child: Slider(
            value: durationMs.toDouble(),
            min: 100,
            max: 2000,
            divisions: 19,
            label: '${durationMs}ms',
            onChanged: (value) => onChanged(value.round()),
          ),
        ),
      ],
    );
  }
}
