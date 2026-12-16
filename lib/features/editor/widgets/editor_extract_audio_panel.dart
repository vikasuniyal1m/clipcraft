// Audio → Extract Audio — pick a clip, extract, show progress.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/video_clip.dart';
import '../utils/timeline_layout.dart';
import 'editor_tool_panel_shell.dart';

/// Inline Extract Audio chrome under the preview.
class EditorExtractAudioPanel extends StatelessWidget {
  const EditorExtractAudioPanel({
    super.key,
    required this.clips,
    required this.selectedClipId,
    required this.onSelectClip,
    required this.onExtract,
    required this.onConfirm,
    required this.onBack,
    this.extracting = false,
    this.progress = 0,
    this.errorMessage,
  });

  final List<VideoClip> clips;
  final String? selectedClipId;
  final ValueChanged<String> onSelectClip;
  final VoidCallback onExtract;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final bool extracting;
  final double progress;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final selected = clips.where((c) => c.id == selectedClipId).firstOrNull;

    return EditorToolPanelShell(
      title: 'Extract Audio',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 196,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: clips.isEmpty
            ? Center(
                child: Text(
                  'Add a video first',
                  style: TextStyle(
                    color: home.actionLabelColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            : SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: clips.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final clip = clips[index];
                        final isSelected = clip.id == selectedClipId;
                        final label = clip.originalFileName?.trim().isNotEmpty ==
                                true
                            ? clip.originalFileName!
                            : 'Clip ${index + 1}';
                        return ChoiceChip(
                          label: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          selected: isSelected,
                          onSelected: extracting
                              ? null
                              : (_) => onSelectClip(clip.id),
                          selectedColor: home.linkTextColor,
                          labelStyle: TextStyle(
                            color: isSelected
                                ? home.actionIconColor
                                : home.actionLabelColor,
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                            fontSize: 12,
                          ),
                          backgroundColor: home.createCardColor,
                          side: BorderSide.none,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    selected == null
                        ? 'Select a video clip'
                        : 'Extract ${formatPreciseDurationMs(selected.visibleDurationMs)} of audio',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: home.actionLabelColor,
                      fontSize: 12,
                    ),
                  ),
                  if (extracting) ...[
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: progress.clamp(0.05, 1),
                      color: home.linkTextColor,
                      backgroundColor:
                          home.linkTextColor.withValues(alpha: 0.18),
                    ),
                  ],
                  if (errorMessage != null && errorMessage!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      errorMessage!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.icon(
                      onPressed: extracting || selected == null
                          ? null
                          : onExtract,
                      style: FilledButton.styleFrom(
                        backgroundColor: home.actionCollageColor,
                        foregroundColor: home.actionIconColor,
                        minimumSize: const Size(48, 40),
                      ),
                      icon: extracting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.audio_file_rounded, size: 18),
                      label: Text(extracting ? 'Extracting…' : 'Extract'),
                    ),
                  ),
                ],
                ),
              ),
      ),
    );
  }
}
