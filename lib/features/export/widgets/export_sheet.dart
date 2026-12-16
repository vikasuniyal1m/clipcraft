// Export bottom sheet — resolution picker, progress, save, share.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/paid_feature_flags.dart';
import '../../../core/widgets/custom_bottom_sheet.dart';
import '../../../core/widgets/custom_button.dart';
import '../../editor/providers/brand_kit_provider.dart';
import '../../editor/providers/editor_action_provider.dart';
import '../../editor/providers/editor_playback_provider.dart';
import '../../editor/providers/editor_provider.dart';
import '../../editor/utils/export_thumbnail.dart';
import '../../projects/models/editor_project.dart';
import '../models/export_settings.dart';
import '../providers/export_action_provider.dart';
import '../utils/export_honesty.dart';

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
  ExportPlatformPreset _platform = ExportPlatformPreset.custom;
  int _fps = 30;
  bool _exportSrt = false;
  bool _watermark = false;
  // Only used when [kPaidCloudFeaturesEnabled] is true.
  bool _c2pa = false;
  bool _cloudRender = false;
  bool _coverBusy = false;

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
    if (exportBlockedByHonesty(widget.project)) return;
    final brand = ref.read(brandKitProvider);
    await ref.read(exportActionProvider.notifier).exportProject(
          projectId: widget.project.id,
          settings: ExportSettings(
            resolution: _resolution,
            fps: _fps,
            platform: _platform,
            exportSrt: _exportSrt,
            watermarkEnabled: _watermark,
            watermarkText: brand.displayName,
            c2paEnabled: kPaidCloudFeaturesEnabled && _c2pa,
            preferCloudRender: kPaidCloudFeaturesEnabled && _cloudRender,
            previewCanvasSize: ref.read(editorPreviewCanvasSizeProvider),
          ),
        );
  }

  Future<void> _cancelExport() async {
    await ref.read(exportActionProvider.notifier).cancelExport();
  }

  Future<void> _captureCover() async {
    if (_coverBusy) return;
    setState(() => _coverBusy = true);
    final playback = ref.read(editorPlaybackProvider);
    final timelineMs = playback.playheadTimelineMs > 0
        ? playback.playheadTimelineMs
        : playback.position.inMilliseconds;
    final variants = await captureCoverThumbnailVariants(
      project: widget.project,
      playheadTimelineMs: timelineMs,
      count: 4,
    );
    if (!mounted) return;
    if (variants.isEmpty) {
      setState(() => _coverBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not capture cover frames')),
      );
      return;
    }
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: SizedBox(
            height: 220,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Text(
                    'Pick cover variant',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: variants.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 10),
                    itemBuilder: (context, index) {
                      final item = variants[index];
                      return InkWell(
                        onTap: () => Navigator.pop(ctx, item.path),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: AspectRatio(
                            aspectRatio: 9 / 16,
                            child: Image.file(
                              File(item.path),
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (!mounted) return;
    if (picked == null) {
      setState(() => _coverBusy = false);
      return;
    }
    final chosen = variants.firstWhere(
      (v) => v.path == picked,
      orElse: () => variants.first,
    );
    final ok = await ref.read(editorActionProvider.notifier).setCoverThumbnail(
          projectId: widget.project.id,
          timelineMs: chosen.timelineMs,
        );
    if (!mounted) return;
    setState(() => _coverBusy = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(ok ? 'Cover variant saved' : 'Could not save cover'),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final exportState = ref.watch(exportActionProvider);
    final (outW, outH) = _resolution.outputSize(widget.project.canvas);
    final honestyWarnings = analyzeExportHonesty(widget.project);
    final exportBlocked = exportBlockedByHonesty(widget.project);

    final isRunning = exportState is ExportUiRunning;

    return PopScope(
      canPop: !isRunning,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && isRunning && context.mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text(
                  'Export in progress. Tap Cancel export to stop.',
                ),
                duration: Duration(seconds: 2),
              ),
            );
        }
      },
      child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.82,
      ),
      child: SingleChildScrollView(
        child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Export video', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppConstants.compactPadding),
        for (final warning in honestyWarnings) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: switch (warning.severity) {
                ExportWarningSeverity.blocking =>
                  theme.colorScheme.errorContainer.withValues(alpha: 0.45),
                ExportWarningSeverity.warning =>
                  theme.colorScheme.tertiaryContainer.withValues(alpha: 0.35),
                ExportWarningSeverity.info =>
                  theme.colorScheme.primaryContainer.withValues(alpha: 0.35),
              },
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: switch (warning.severity) {
                  ExportWarningSeverity.blocking => theme.colorScheme.error,
                  ExportWarningSeverity.warning => theme.colorScheme.tertiary,
                  ExportWarningSeverity.info => theme.colorScheme.primary,
                }.withValues(alpha: 0.35),
                width: 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  switch (warning.severity) {
                    ExportWarningSeverity.blocking => Icons.block_rounded,
                    ExportWarningSeverity.warning => Icons.warning_amber_rounded,
                    ExportWarningSeverity.info => Icons.info_outline_rounded,
                  },
                  color: switch (warning.severity) {
                    ExportWarningSeverity.blocking => theme.colorScheme.error,
                    ExportWarningSeverity.warning => theme.colorScheme.tertiary,
                    ExportWarningSeverity.info => theme.colorScheme.primary,
                  },
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    warning.message,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppConstants.compactPadding),
        Text('Platform', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in ExportPlatformPreset.values)
              ChoiceChip(
                label: Text(preset.label),
                selected: _platform == preset,
                onSelected: exportState is ExportUiRunning
                    ? null
                    : (_) {
                        setState(() {
                          _platform = preset;
                          if (preset != ExportPlatformPreset.custom) {
                            _resolution = preset.resolution;
                            _fps = preset.fps;
                          }
                        });
                      },
              ),
          ],
        ),
        const SizedBox(height: 12),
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
                  setState(() {
                    _resolution = selection.first;
                    _platform = ExportPlatformPreset.custom;
                  });
                },
        ),
        const SizedBox(height: 12),
        Text('Frame rate', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 30, label: Text('30 fps')),
            ButtonSegment(value: 60, label: Text('60 fps')),
          ],
          selected: {_fps},
          onSelectionChanged: exportState is ExportUiRunning
              ? null
              : (selection) {
                  setState(() {
                    _fps = selection.first;
                    _platform = ExportPlatformPreset.custom;
                  });
                },
        ),
        const SizedBox(height: 8),
        Text(
          'Output: ${outW}x$outH @ ${_fps}fps · H.264 MP4'
          '${_platform == ExportPlatformPreset.custom ? '' : ' · ${_platform.label}'}',
          style: theme.textTheme.bodySmall,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Also export .srt captions', style: theme.textTheme.bodyMedium),
          subtitle: Text(
            'Sidecar subtitle file from Auto Captions',
            style: theme.textTheme.bodySmall,
          ),
          value: _exportSrt,
          onChanged: exportState is ExportUiRunning
              ? null
              : (value) => setState(() => _exportSrt = value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Watermark', style: theme.textTheme.bodyMedium),
          subtitle: Text(
            'Burn “${ref.watch(brandKitProvider).displayName}” in the corner',
            style: theme.textTheme.bodySmall,
          ),
          value: _watermark,
          onChanged: exportState is ExportUiRunning
              ? null
              : (value) => setState(() => _watermark = value),
        ),
        if (_watermark)
          TextFormField(
            initialValue: ref.read(brandKitProvider).displayName,
            decoration: const InputDecoration(
              labelText: 'Brand name',
              isDense: true,
            ),
            enabled: exportState is! ExportUiRunning,
            onChanged: (v) {
              unawaited(
                ref.read(brandKitProvider.notifier).update(displayName: v),
              );
            },
          ),
        // Paid / cloud-only (C2PA signed + remote render) — hidden while
        // [kPaidCloudFeaturesEnabled] is false so local export stays clean.
        if (kPaidCloudFeaturesEnabled) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('C2PA provenance', style: theme.textTheme.bodyMedium),
            subtitle: Text(
              'Write a .c2pa.json sidecar claim next to the MP4',
              style: theme.textTheme.bodySmall,
            ),
            value: _c2pa,
            onChanged: exportState is ExportUiRunning
                ? null
                : (value) => setState(() => _c2pa = value),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title:
                Text('Prefer cloud render', style: theme.textTheme.bodyMedium),
            subtitle: Text(
              'Queue remote job when available — otherwise on-device',
              style: theme.textTheme.bodySmall,
            ),
            value: _cloudRender,
            onChanged: exportState is ExportUiRunning
                ? null
                : (value) => setState(() => _cloudRender = value),
          ),
        ],
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            Icons.image_outlined,
            color: theme.colorScheme.primary,
          ),
          title: Text('Cover thumbnail', style: theme.textTheme.bodyMedium),
          subtitle: Text(
            widget.project.coverThumbnailPath?.trim().isNotEmpty == true
                ? 'Custom cover set — tap to replace from playhead'
                : 'Save the current playhead frame as project cover',
            style: theme.textTheme.bodySmall,
          ),
          trailing: _coverBusy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : TextButton(
                  onPressed: exportState is ExportUiRunning ||
                          widget.project.videoClips.isEmpty
                      ? null
                      : _captureCover,
                  child: Text(
                    widget.project.coverThumbnailPath?.trim().isNotEmpty == true
                        ? 'Replace'
                        : 'Capture',
                  ),
                ),
        ),
        const SizedBox(height: AppConstants.defaultPadding),
        switch (exportState) {
          ExportUiIdle() => CustomButton(
              label: exportBlocked ? 'Fix preview-only effects' : 'Export MP4',
              onPressed: exportBlocked ? null : _startExport,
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
          ExportUiDone(:final savedToGallery, :final galleryError) => Column(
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
                      ? 'Saved to gallery · ${ExportActionNotifier.galleryAlbum} album'
                      : 'Export complete',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
                if (galleryError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    galleryError,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: AppConstants.defaultPadding),
                CustomButton(
                  label: savedToGallery
                      ? 'Open in gallery'
                      : (galleryError != null
                          ? 'Retry save to gallery'
                          : 'Save to gallery'),
                  isLoading: false,
                  onPressed: savedToGallery
                      ? () async {
                          final opened = await ref
                              .read(exportActionProvider.notifier)
                              .openSavedVideo();
                          if (!opened && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Could not open video in gallery. Use Share instead.',
                                ),
                              ),
                            );
                          }
                        }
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
          ExportUiError(:final message) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
        ),
      ),
      ),
    );
  }
}
