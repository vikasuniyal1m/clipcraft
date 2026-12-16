// Video clip actions shown when a timeline video clip is tapped (InShot-style).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import 'editor_tool_action_tile.dart';
import 'editor_tool_panel_shell.dart';

/// Clip-level video edits after selecting a filmstrip clip.
enum EditorVideoClipAction {
  reverse,
  rotate,
  cutout,
  personCutout,
  magicErase,
  reframe,
  privacyBlur,
  stabilize,
  split,
  freeze,
  duplicate,
  /// Move clip to B-roll lane (overlay) or back to main.
  toggleBroll,
  /// Add opacity/transform keyframe at the playhead.
  addKeyframe,
  /// Chapter marker at the playhead (relative to clip).
  addMarker,
  delete,
}

/// Horizontal action strip for a selected video clip.
class EditorVideoClipPanel extends StatelessWidget {
  const EditorVideoClipPanel({
    super.key,
    required this.onConfirm,
    required this.onAction,
    this.canDelete = true,
    this.reversed = false,
    this.reverseBusy = false,
    this.rotateSelected = false,
    this.cutoutSelected = false,
    this.cutoutActive = false,
    this.personCutout = false,
    this.personCutoutBusy = false,
    this.magicErase = false,
    this.magicEraseBusy = false,
    this.freezeBusy = false,
    this.reframeBusy = false,
    this.privacyBlur = false,
    this.privacyBlurBusy = false,
    this.stabilize = false,
    this.stabilizeBusy = false,
    this.isBroll = false,
    this.keyframeCount = 0,
  });

  final VoidCallback onConfirm;
  final ValueChanged<EditorVideoClipAction> onAction;

  /// When false, Delete stays visible but disabled (e.g. last clip).
  final bool canDelete;

  /// Whether reverse is currently enabled on the selected clip.
  final bool reversed;

  /// True while a reverse bake is running.
  final bool reverseBusy;

  /// Highlight Rotate when its subpanel is open.
  final bool rotateSelected;

  /// Highlight Cutout when its subpanel is open.
  final bool cutoutSelected;

  /// Whether the clip already has background removal turned on.
  final bool cutoutActive;

  /// ML person BG remove toggle.
  final bool personCutout;

  /// True while ML person cutout bake is running.
  final bool personCutoutBusy;

  /// Magic erase heal toggle.
  final bool magicErase;

  /// True while magic-erase frame grab / bake is running.
  final bool magicEraseBusy;

  /// True while a freeze-frame bake is running.
  final bool freezeBusy;

  /// True while Auto Reframe is detecting a face.
  final bool reframeBusy;

  /// Whether Privacy Blur is currently enabled on the selected clip.
  final bool privacyBlur;

  /// True while a privacy-blur bake is running.
  final bool privacyBlurBusy;

  /// Whether Stabilize is currently enabled on the selected clip.
  final bool stabilize;

  /// True while a stabilize bake is running.
  final bool stabilizeBusy;

  /// Whether the clip is on the B-roll / overlay lane.
  final bool isBroll;

  /// How many transform keyframes the clip already has.
  final int keyframeCount;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final actions = <({
      EditorVideoClipAction id,
      String label,
      IconData icon,
      Color color,
      bool enabled,
      bool selected,
    })>[
      (
        id: EditorVideoClipAction.reverse,
        label: reverseBusy ? '…' : (reversed ? 'Reversed' : 'Reverse'),
        icon: Icons.replay_rounded,
        color: home.actionVideoColor,
        enabled: !reverseBusy,
        selected: reversed,
      ),
      (
        id: EditorVideoClipAction.rotate,
        label: 'Rotate',
        icon: Icons.crop_rotate_rounded,
        color: home.actionPhotoColor,
        enabled: true,
        selected: rotateSelected,
      ),
      (
        id: EditorVideoClipAction.cutout,
        label: cutoutActive ? 'Cutout on' : 'Cutout',
        icon: Icons.auto_fix_high_rounded,
        color: home.actionCollageColor,
        enabled: true,
        selected: cutoutSelected || cutoutActive,
      ),
      (
        id: EditorVideoClipAction.personCutout,
        label: personCutoutBusy
            ? '…'
            : (personCutout ? 'Person On' : 'Person BG'),
        icon: Icons.person_outline_rounded,
        color: const Color(0xFF06B6D4),
        enabled: !personCutoutBusy,
        selected: personCutout,
      ),
      (
        id: EditorVideoClipAction.magicErase,
        label: magicEraseBusy
            ? '…'
            : (magicErase ? 'Erase On' : 'Magic Erase'),
        icon: Icons.auto_fix_off_rounded,
        color: const Color(0xFFF43F5E),
        enabled: !magicEraseBusy,
        selected: magicErase,
      ),
      (
        id: EditorVideoClipAction.reframe,
        label: reframeBusy ? '…' : 'Reframe',
        icon: Icons.center_focus_strong_rounded,
        color: const Color(0xFFF59E0B),
        enabled: !reframeBusy,
        selected: false,
      ),
      (
        id: EditorVideoClipAction.privacyBlur,
        label: privacyBlurBusy ? '…' : (privacyBlur ? 'Blur On' : 'Privacy Blur'),
        icon: Icons.blur_circular,
        color: const Color(0xFF64748B),
        enabled: !privacyBlurBusy,
        selected: privacyBlur,
      ),
      (
        id: EditorVideoClipAction.stabilize,
        label: stabilizeBusy
            ? '…'
            : (stabilize ? 'Stable' : 'Stabilize'),
        icon: Icons.motion_photos_on_rounded,
        color: const Color(0xFF14B8A6),
        enabled: !stabilizeBusy,
        selected: stabilize,
      ),
      (
        id: EditorVideoClipAction.split,
        label: 'Split',
        icon: Icons.call_split_rounded,
        color: home.linkTextColor,
        enabled: true,
        selected: false,
      ),
      (
        id: EditorVideoClipAction.freeze,
        label: freezeBusy ? '…' : 'Freeze',
        icon: Icons.ac_unit_rounded,
        color: const Color(0xFF38BDF8),
        enabled: !freezeBusy,
        selected: false,
      ),
      (
        id: EditorVideoClipAction.toggleBroll,
        label: isBroll ? 'Main lane' : 'B-roll',
        icon: isBroll
            ? Icons.view_agenda_outlined
            : Icons.picture_in_picture_alt_outlined,
        color: const Color(0xFFA855F7),
        enabled: true,
        selected: isBroll,
      ),
      (
        id: EditorVideoClipAction.addKeyframe,
        label: keyframeCount > 0 ? 'KF ($keyframeCount)' : 'Keyframe',
        icon: Icons.timeline_rounded,
        color: const Color(0xFFF59E0B),
        enabled: true,
        selected: keyframeCount > 0,
      ),
      (
        id: EditorVideoClipAction.addMarker,
        label: 'Marker',
        icon: Icons.flag_outlined,
        color: const Color(0xFFE11D48),
        enabled: true,
        selected: false,
      ),
      (
        id: EditorVideoClipAction.duplicate,
        label: 'Duplicate',
        icon: Icons.content_copy_rounded,
        color: const Color(0xFF10B981),
        enabled: true,
        selected: false,
      ),
      (
        id: EditorVideoClipAction.delete,
        label: 'Delete',
        icon: Icons.delete_outline_rounded,
        color: const Color(0xFFEF4444),
        enabled: canDelete,
        selected: false,
      ),
    ];

    return EditorToolPanelShell(
      title: 'Video clip',
      onConfirm: onConfirm,
      height: 148,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: actions.length,
          separatorBuilder: (_, _) => const SizedBox(width: 2),
          itemBuilder: (context, index) {
            final action = actions[index];
            return SizedBox(
              width: 72,
              child: EditorToolActionTile(
                label: action.label,
                icon: action.icon,
                color: action.color,
                iconSize: 40,
                showAddBadge: false,
                enabled: action.enabled,
                selected: action.selected,
                onTap: () => onAction(action.id),
              ),
            );
          },
        ),
      ),
    );
  }
}
