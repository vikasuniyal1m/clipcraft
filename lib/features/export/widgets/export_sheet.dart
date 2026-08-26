// Export bottom sheet — resolution picker, progress, save, share.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/widgets/custom_bottom_sheet.dart';
import '../../../core/widgets/custom_button.dart';
import '../../projects/models/editor_project.dart';
import '../models/export_settings.dart';
import '../providers/export_action_provider.dart';

/// Opens the export sheet for [project].
Future<void> showEditorExportSheet({
  required BuildContext context,
  required WidgetRef ref,
  required EditorProject project,
}) {
  return showCustomBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    child: _ExportSheetBody(project: project),
  );
}

class _ExportSheetBody extends ConsumerStatefulWidget {
  const _ExportSheetBody({required this.project});

  final EditorProject project;

  @override
  ConsumerState<_ExportSheetBody> createState() => _ExportSheetBodyState();
}

class _ExportSheetBodyState extends ConsumerState<_ExportSheetBody> {
  ExportResolution _resolution = ExportResolution.p1080;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final state = ref.read(exportActionProvider);
      if (state is! ExportUiRunning) {
        ref.read(exportActionProvider.notifier).reset();
      }
    });
  }

  Future<void> _startExport() async {
    await ref.read(exportActionProvider.notifier).exportProject(
          projectId: widget.project.id,
          settings: ExportSettings(resolution: _resolution),
        );
  }

  Future<void> _cancelExport() async {
    await ref.read(exportActionProvider.notifier).cancelExport();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final exportState = ref.watch(exportActionProvider);
    final (outW, outH) = _resolution.outputSize(widget.project.canvas);
    final hasGifStickers = widget.project.stickerLayers.any((l) => l.isGif);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Export video', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppConstants.compactPadding),
        if (hasGifStickers)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.errorContainer.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: theme.colorScheme.error.withValues(alpha: 0.4),
                width: 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: theme.colorScheme.error,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Animated GIF stickers cannot be exported. '
                    'Remove GIF stickers or export as static images before exporting.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: AppConstants.compactPadding),
        Text('Resolution', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        SegmentedButton<ExportResolution>(
          segments: ExportResolution.values
              .map(
                (value) => ButtonSegment(
                  value: value,
                  label: Text(value.label),
                ),
              )
              .toList(),
          selected: {_resolution},
          onSelectionChanged: exportState is ExportUiRunning
              ? null
              : (selection) {
                  setState(() => _resolution = selection.first);
                },
        ),
        const SizedBox(height: 8),
        Text(
          'Output: ${outW}x$outH @ 30fps · H.264 MP4',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: AppConstants.defaultPadding),
        switch (exportState) {
          ExportUiIdle() => CustomButton(
              label: 'Export MP4',
              onPressed: _startExport,
            ),
          ExportUiRunning(:final progress, :final stage) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LinearProgressIndicator(value: progress.clamp(0.0, 1.0)),
                const SizedBox(height: 12),
                Text(stage, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 8),
                Text(
                  '${(progress * 100).round()}%',
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: AppConstants.compactPadding),
                CustomButton(
                  label: 'Cancel export',
                  onPressed: _cancelExport,
                ),
              ],
            ),
          ExportUiDone(:final savedToGallery) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.check_circle_outline,
                  color: theme.colorScheme.primary,
                  size: 40,
                ),
                const SizedBox(height: 8),
                Text(
                  savedToGallery
                      ? 'Saved to gallery'
                      : 'Export complete',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: AppConstants.defaultPadding),
                CustomButton(
                  label: savedToGallery ? 'Saved' : 'Save to gallery',
                  isLoading: false,
                  onPressed: savedToGallery
                      ? null
                      : () => ref
                          .read(exportActionProvider.notifier)
                          .saveToGallery(),
                ),
                const SizedBox(height: AppConstants.compactPadding),
                CustomButton(
                  label: 'Share',
                  onPressed: () => ref
                      .read(exportActionProvider.notifier)
                      .shareExport(),
                ),
                const SizedBox(height: AppConstants.compactPadding),
                TextButton(
                  onPressed: () {
                    ref.read(exportActionProvider.notifier).reset();
                    Navigator.of(context).pop();
                  },
                  child: const Text('Done'),
                ),
              ],
            ),
          ExportUiError(:final message, :final code) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (code == 'GIF_EXPORT_NOT_SUPPORTED')
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.errorContainer.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: theme.colorScheme.error.withValues(alpha: 0.4),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.gif_box_rounded,
                          color: theme.colorScheme.error,
                          size: 24,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            message,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Text(
                    message,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                const SizedBox(height: AppConstants.compactPadding),
                CustomButton(
                  label: 'Try again',
                  onPressed: () {
                    ref.read(exportActionProvider.notifier).reset();
                  },
                ),
              ],
            ),
        },
      ],
    );
  }
}
