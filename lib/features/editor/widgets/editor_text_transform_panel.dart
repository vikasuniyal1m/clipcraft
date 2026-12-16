// Text transform panel — compact position / scale / rotation controls.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/motion_track_point.dart';
import '../../projects/models/text_layer.dart';
import 'editor_tool_panel_shell.dart';

/// Transform controls for a selected [TextLayer].
class EditorTextTransformPanel extends StatelessWidget {
  const EditorTextTransformPanel({
    super.key,
    required this.layer,
    required this.onConfirm,
    required this.onBack,
    required this.onX,
    required this.onY,
    required this.onScale,
    required this.onRotation,
    required this.onOpacity,
    this.trackClipOptions = const [],
    this.onTrackClip,
    this.onPoseTrackTarget,
    this.poseTrackBusy = false,
  });

  final TextLayer layer;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<double> onX;
  final ValueChanged<double> onY;
  final ValueChanged<double> onScale;
  final ValueChanged<int> onRotation;
  final ValueChanged<double> onOpacity;

  /// Clips the layer can follow (id + label). Empty hides the control.
  final List<({String id, String label})> trackClipOptions;
  final ValueChanged<String?>? onTrackClip;

  /// `hand` / `body` / `face` bake, or null to clear pose track.
  final ValueChanged<String?>? onPoseTrackTarget;
  final bool poseTrackBusy;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final sliderTheme = SliderTheme.of(context).copyWith(
      activeTrackColor: home.actionVideoColor,
      inactiveTrackColor: home.actionVideoColor.withValues(alpha: 0.22),
      thumbColor: home.actionVideoColor,
      trackHeight: 2.5,
    );

    return EditorToolPanelShell(
      title: 'Transform',
      onBack: onBack,
      onConfirm: onConfirm,
      height: onPoseTrackTarget != null || trackClipOptions.isNotEmpty
          ? 268
          : 176,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: Column(
          children: [
            if (onPoseTrackTarget != null) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'MOTION TRACK',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: home.actionLabelColor,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              if (poseTrackBusy)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final entry in <(String?, String)>[
                    (null, 'Off'),
                    (MotionTrackTargets.hand, 'Hand'),
                    (MotionTrackTargets.body, 'Body'),
                    (MotionTrackTargets.face, 'Face'),
                  ])
                    ChoiceChip(
                      label: Text(
                        entry.$2,
                        style: const TextStyle(fontSize: 11),
                      ),
                      selected: entry.$1 == null
                          ? layer.motionTrackPoints.isEmpty &&
                              layer.motionTrackTarget == null
                          : layer.motionTrackTarget == entry.$1 &&
                              layer.motionTrackPoints.isNotEmpty,
                      onSelected: poseTrackBusy
                          ? null
                          : (_) => onPoseTrackTarget!(entry.$1),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            if (trackClipOptions.isNotEmpty && onTrackClip != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Text(
                      'Follow',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: home.actionLabelColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String?>(
                          isExpanded: true,
                          value: layer.trackClipId != null &&
                                  trackClipOptions
                                      .any((o) => o.id == layer.trackClipId)
                              ? layer.trackClipId
                              : null,
                          hint: Text(
                            'Off',
                            style: TextStyle(
                              fontSize: 12,
                              color: home.actionLabelColor,
                            ),
                          ),
                          items: [
                            DropdownMenuItem<String?>(
                              value: null,
                              child: Text(
                                'Off',
                                style: TextStyle(color: home.brandTextColor),
                              ),
                            ),
                            for (final opt in trackClipOptions)
                              DropdownMenuItem<String?>(
                                value: opt.id,
                                child: Text(
                                  opt.label,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      TextStyle(color: home.brandTextColor),
                                ),
                              ),
                          ],
                          onChanged: poseTrackBusy ? null : onTrackClip,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            _sliderRow(
              label: 'X',
              valueLabel: layer.x.toStringAsFixed(2),
              child: SliderTheme(
                data: sliderTheme,
                child: Slider(
                  value: layer.x,
                  min: -1,
                  max: 1,
                  divisions: 200,
                  onChanged: onX,
                ),
              ),
            ),
            _sliderRow(
              label: 'Y',
              valueLabel: layer.y.toStringAsFixed(2),
              child: SliderTheme(
                data: sliderTheme,
                child: Slider(
                  value: layer.y,
                  min: -1,
                  max: 1,
                  divisions: 200,
                  onChanged: onY,
                ),
              ),
            ),
            _sliderRow(
              label: 'Size',
              valueLabel: '${layer.scale.toStringAsFixed(1)}x',
              child: SliderTheme(
                data: sliderTheme,
                child: Slider(
                  value: layer.scale,
                  min: 0.1,
                  max: 5,
                  divisions: 49,
                  onChanged: onScale,
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: _sliderRow(
                    label: 'Rot',
                    valueLabel: '${layer.rotation}°',
                    child: SliderTheme(
                      data: sliderTheme,
                      child: Slider(
                        value: layer.rotation.toDouble(),
                        min: -180,
                        max: 180,
                        divisions: 360,
                        onChanged: (v) => onRotation(v.round()),
                      ),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    onX(0);
                    onY(0);
                  },
                  child: Text(
                    'Center',
                    style: TextStyle(
                      color: home.linkTextColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _sliderRow({
    required String label,
    required String valueLabel,
    required Widget child,
  }) {
    return Row(
      children: [
        SizedBox(
          width: 34,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.grey,
            ),
          ),
        ),
        SizedBox(
          width: 36,
          child: Text(
            valueLabel,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
          ),
        ),
        Expanded(child: child),
      ],
    );
  }
}
