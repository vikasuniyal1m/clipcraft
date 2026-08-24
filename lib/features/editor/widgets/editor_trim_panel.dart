// Trim controls for the selected clip (in/out + apply + delete).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/widgets/custom_button.dart';
import '../../../core/widgets/custom_dialog.dart';
import '../../projects/models/video_clip.dart';
import '../providers/editor_action_provider.dart';
import '../providers/editor_provider.dart';
import '../utils/timeline_layout.dart';

/// Slider + actions to trim the selected [clip].
class EditorTrimPanel extends ConsumerStatefulWidget {
  /// Creates trim controls for [clip] in [projectId].
  const EditorTrimPanel({
    super.key,
    required this.projectId,
    required this.clip,
    required this.isBusy,
  });

  /// Parent project id for save/delete actions.
  final String projectId;

  /// Clip being trimmed.
  final VideoClip clip;

  /// Whether an editor mutation is in flight.
  final bool isBusy;

  @override
  ConsumerState<EditorTrimPanel> createState() => _EditorTrimPanelState();
}

class _EditorTrimPanelState extends ConsumerState<EditorTrimPanel> {
  late RangeValues _range;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _syncFromClip(widget.clip);
  }

  @override
  void didUpdateWidget(covariant EditorTrimPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clip.id != widget.clip.id) {
      _syncFromClip(widget.clip);
      ref.read(trimPreviewProvider(widget.clip.id).notifier).state = null;
    } else if (!_dirty &&
        (oldWidget.clip.trimStartMs != widget.clip.trimStartMs ||
            oldWidget.clip.effectiveTrimEndMs !=
                widget.clip.effectiveTrimEndMs)) {
      _syncFromClip(widget.clip);
    }
  }

  void _syncFromClip(VideoClip clip) {
    _range = RangeValues(
      clip.trimStartMs.toDouble(),
      clip.effectiveTrimEndMs.toDouble(),
    );
    _dirty = false;
  }

  void _onRangeChanged(RangeValues values) {
    final clamped = clampTrimRange(
      clip: widget.clip,
      startMs: values.start.round(),
      endMs: values.end.round(),
    );
    setState(() {
      _range = RangeValues(
        clamped.startMs.toDouble(),
        clamped.endMs.toDouble(),
      );
      _dirty = true;
    });
    ref.read(trimPreviewProvider(widget.clip.id).notifier).state = (
      startMs: clamped.startMs,
      endMs: clamped.endMs,
    );
  }

  Future<void> _applyTrim() async {
    final success = await ref.read(editorActionProvider.notifier).applyTrim(
          projectId: widget.projectId,
          clipId: widget.clip.id,
          trimStartMs: _range.start.round(),
          trimEndMs: _range.end.round(),
        );
    if (!mounted || !success) return;
    setState(() => _dirty = false);
    ref.read(trimPreviewProvider(widget.clip.id).notifier).state = null;
  }

  Future<void> _deleteClip() async {
    final confirmed = await showCustomDialog(
      context: context,
      title: 'Delete clip?',
      message: 'This clip will be removed from the project timeline.',
      confirmLabel: 'Delete',
      cancelLabel: 'Cancel',
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    await ref.read(editorActionProvider.notifier).deleteClip(
          projectId: widget.projectId,
          clipId: widget.clip.id,
        );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxMs = widget.clip.sourceDurationMs.toDouble();
    final visibleMs = (_range.end - _range.start).round();

    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppConstants.defaultRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.compactPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Trim', style: theme.textTheme.titleSmall),
                Text(
                  '${formatDurationMs(_range.start.round())} – '
                  '${formatDurationMs(_range.end.round())} '
                  '(${formatDurationMs(visibleMs)})',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            RangeSlider(
              values: _range,
              min: 0,
              max: maxMs,
              divisions: maxMs >= kMinTrimDurationMs
                  ? ((maxMs - kMinTrimDurationMs) / 100)
                      .round()
                      .clamp(1, 200)
                  : null,
              onChanged: widget.isBusy ? null : _onRangeChanged,
            ),
            Row(
              children: [
                Expanded(
                  child: CustomButton(
                    label: 'Apply trim',
                    expanded: true,
                    isLoading: widget.isBusy,
                    onPressed: !_dirty || widget.isBusy ? null : _applyTrim,
                  ),
                ),
                const SizedBox(width: AppConstants.compactPadding),
                IconButton(
                  tooltip: 'Delete clip',
                  onPressed: widget.isBusy ? null : _deleteClip,
                  icon: Icon(
                    Icons.delete_outline,
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
