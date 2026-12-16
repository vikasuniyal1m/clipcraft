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
  flip,
  spin,
  typewriter,
  pulse,
  bounce,
  shake,
  wobble,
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
  TextAnimationType.flip,
  TextAnimationType.spin,
  TextAnimationType.typewriter,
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
  TextAnimationType.flip,
  TextAnimationType.spin,
];

/// Available loop/emphasis animations.
const loopAnimations = [
  TextAnimationType.none,
  TextAnimationType.pulse,
  TextAnimationType.bounce,
  TextAnimationType.shake,
  TextAnimationType.wobble,
  TextAnimationType.spin,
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
      case TextAnimationType.flip:
        return 'flip';
      case TextAnimationType.spin:
        return 'spin';
      case TextAnimationType.typewriter:
        return 'typewriter';
      case TextAnimationType.pulse:
        return 'pulse';
      case TextAnimationType.bounce:
        return 'bounce';
      case TextAnimationType.shake:
        return 'shake';
      case TextAnimationType.wobble:
        return 'wobble';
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
      case TextAnimationType.flip:
        return 'Flip';
      case TextAnimationType.spin:
        return 'Spin';
      case TextAnimationType.typewriter:
        return 'Typewriter';
      case TextAnimationType.pulse:
        return 'Pulse';
      case TextAnimationType.bounce:
        return 'Bounce';
      case TextAnimationType.shake:
        return 'Shake';
      case TextAnimationType.wobble:
        return 'Wobble';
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
      case TextAnimationType.flip:
        return Icons.flip;
      case TextAnimationType.spin:
        return Icons.rotate_right;
      case TextAnimationType.typewriter:
        return Icons.keyboard;
      case TextAnimationType.pulse:
        return Icons.favorite;
      case TextAnimationType.bounce:
        return Icons.sports_baseball;
      case TextAnimationType.shake:
        return Icons.vibration;
      case TextAnimationType.wobble:
        return Icons.waves;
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
      case 'flip':
        return TextAnimationType.flip;
      case 'spin':
        return TextAnimationType.spin;
      case 'typewriter':
        return TextAnimationType.typewriter;
      case 'pulse':
        return TextAnimationType.pulse;
      case 'bounce':
        return TextAnimationType.bounce;
      case 'shake':
        return TextAnimationType.shake;
      case 'wobble':
        return TextAnimationType.wobble;
      default:
        return TextAnimationType.none;
    }
  }
}

/// Text animation panel widget.
class EditorTextAnimationPanel extends ConsumerStatefulWidget {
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
  ConsumerState<EditorTextAnimationPanel> createState() =>
      _EditorTextAnimationPanelState();
}

enum _AnimTab { inAnim, outAnim, loop }

class _EditorTextAnimationPanelState
    extends ConsumerState<EditorTextAnimationPanel> {
  _AnimTab _tab = _AnimTab.inAnim;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return EditorToolPanelShell(
      title: widget.title,
      onBack: widget.onBack,
      onConfirm: widget.onConfirm,
      height: null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 28,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: _AnimTab.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final tab = _AnimTab.values[index];
                return _tabChip(
                  switch (tab) {
                    _AnimTab.inAnim => 'In',
                    _AnimTab.outAnim => 'Out',
                    _AnimTab.loop => 'Loop',
                  },
                  tab,
                  home,
                );
              },
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 2, 10, 4),
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: switch (_tab) {
                _AnimTab.inAnim => _AnimationSection(
                    title: 'In',
                    animations: inAnimations,
                    selectedAnimation: TextAnimationTypeExtension.fromValue(
                      widget.inAnimation,
                    ),
                    durationMs: widget.inAnimationDurationMs,
                    onAnimationChange: (t) =>
                        widget.onInAnimationChange(t.value),
                    onDurationChange: widget.onInDurationChange,
                    home: home,
                  ),
                _AnimTab.outAnim => _AnimationSection(
                    title: 'Out',
                    animations: outAnimations,
                    selectedAnimation: TextAnimationTypeExtension.fromValue(
                      widget.outAnimation,
                    ),
                    durationMs: widget.outAnimationDurationMs,
                    onAnimationChange: (t) =>
                        widget.onOutAnimationChange(t.value),
                    onDurationChange: widget.onOutDurationChange,
                    home: home,
                  ),
                _AnimTab.loop => _AnimationSection(
                    title: 'Loop',
                    animations: loopAnimations,
                    selectedAnimation: TextAnimationTypeExtension.fromValue(
                      widget.loopAnimation,
                    ),
                    durationMs: widget.loopAnimationDurationMs,
                    onAnimationChange: (t) =>
                        widget.onLoopAnimationChange(t.value),
                    onDurationChange: widget.onLoopDurationChange,
                    home: home,
                  ),
              },
            ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabChip(String label, _AnimTab tab, EditorHomeTheme home) {
    final selected = _tab == tab;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 10)),
      selected: selected,
      onSelected: (_) => setState(() => _tab = tab),
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      selectedColor: home.linkTextColor.withValues(alpha: 0.22),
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
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: animations.length,
            separatorBuilder: (_, _) => const SizedBox(width: 6),
            itemBuilder: (context, index) {
              final animation = animations[index];
              final isSelected = animation == selectedAnimation;
              return _AnimationChip(
                label: animation.label,
                icon: animation.icon,
                isSelected: isSelected,
                onTap: () => onAnimationChange(animation),
                home: home,
              );
            },
          ),
        ),
        const SizedBox(height: 6),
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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
    return Row(
      children: [
        SizedBox(
          width: 52,
          child: Text(
            '${durationMs}ms',
            style: TextStyle(
              color: home.brandTextColor,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Expanded(
          child: SliderTheme(
            data: SliderThemeData(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              activeTrackColor: home.linkTextColor,
              inactiveTrackColor: home.cardShadowColor.withValues(alpha: 0.3),
              thumbColor: home.linkTextColor,
            ),
            child: Slider(
              value: durationMs.toDouble(),
              min: 100,
              max: 2000,
              divisions: 19,
              onChanged: (value) => onChanged(value.round()),
            ),
          ),
        ),
      ],
    );
  }
}
