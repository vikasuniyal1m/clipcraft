// Beat detection controls for a selected audio clip.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../utils/beat_detect.dart';
import 'editor_tool_panel_shell.dart';

/// Shows detected tempo and beat count, and cuts the video on the beat.
class EditorAudioClipBeatPanel extends StatelessWidget {
  const EditorAudioClipBeatPanel({
    super.key,
    required this.onConfirm,
    required this.onBack,
    required this.sensitivity,
    required this.onSensitivityPreview,
    required this.onSensitivityCommit,
    required this.onSyncCuts,
    required this.onRetry,
    this.analysis,
    this.loading = false,
    this.syncing = false,
    this.beatsInClip = 0,
    this.errorMessage,
  });

  final VoidCallback onConfirm;
  final VoidCallback onBack;

  /// Detection sensitivity, 0…1.
  final double sensitivity;
  final ValueChanged<double> onSensitivityPreview;
  final ValueChanged<double> onSensitivityCommit;

  /// Splits the video clips at every beat under this track.
  final VoidCallback onSyncCuts;

  /// Re-runs detection after a failure that a second attempt might survive.
  final VoidCallback onRetry;

  /// True when the analysis failed for a reason retrying could fix.
  bool get _canRetry =>
      !loading &&
      (analysis != null &&
          ((analysis!.status == BeatDetectionStatus.timedOut ||
                  analysis!.status == BeatDetectionStatus.noAudio) ||
              (analysis!.isEmpty && analysis!.durationMs == 0)));

  /// Latest result, or null while the first analysis runs.
  final BeatAnalysis? analysis;
  final bool loading;
  final bool syncing;

  /// How many detected beats fall inside the clip's trimmed window.
  final int beatsInClip;
  final String? errorMessage;

  /// One line telling the user what happened and what to do next.
  String _hint() {
    if (loading) return 'Listening for beats…';
    if (beatsInClip > 0) {
      return 'Cuts the video at each of the $beatsInClip beats';
    }
    return switch (analysis?.status) {
      BeatDetectionStatus.noAudio => 'No audio could be read from this track.',
      BeatDetectionStatus.silent =>
        'This track is silent, so there is '
            'nothing to find a beat in.',
      BeatDetectionStatus.noBeats =>
        'No clear beat here — drag sensitivity right to catch softer hits.',
      BeatDetectionStatus.timedOut =>
        'Reading this audio took too long. Tap retry to try again.',
      // Beats exist in the track but none inside this clip's trimmed part.
      BeatDetectionStatus.ok =>
        'Beats fall outside this clip — trim it wider to include some.',
      null => 'Select an audio clip to find its beat.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final hasTempo = analysis != null && analysis!.bpm > 0 && analysis!.beatMs.isNotEmpty;
    final bpm = hasTempo ? analysis!.displayBpm : null;
    final busy = loading || syncing;
    final canSync = !busy && beatsInClip > 0;

    return EditorToolPanelShell(
      title: 'Beat',
      onBack: onBack,
      onConfirm: onConfirm,
      // Matches the other audio subpanels so the timeline keeps its room.
      height: 188,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        // Scrolls so a short dock clips gracefully instead of overflowing.
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _Stat(
                    label: 'Tempo',
                    value: loading
                        ? '…'
                        : bpm == null
                        ? '—'
                        : '$bpm BPM',
                    color: home.actionVideoColor,
                  ),
                  const SizedBox(width: 10),
                  _Stat(
                    label: 'Beats here',
                    value: loading ? '…' : '$beatsInClip',
                    color: home.actionPhotoColor,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Sensitivity',
                style: TextStyle(
                  color: home.brandTextColor,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: home.linkTextColor,
                  inactiveTrackColor: home.linkTextColor.withValues(
                    alpha: 0.22,
                  ),
                  thumbColor: home.linkTextColor,
                  trackHeight: 3,
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 14,
                  ),
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 7,
                  ),
                ),
                child: SizedBox(
                  height: 30,
                  child: Slider(
                    value: sensitivity.clamp(0.0, 1.0),
                    onChanged: busy ? null : onSensitivityPreview,
                    onChangeEnd: busy ? null : onSensitivityCommit,
                  ),
                ),
              ),
              if (errorMessage != null && errorMessage!.isNotEmpty)
                Text(
                  errorMessage!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                )
              else
                Text(
                  _hint(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: home.actionLabelColor, fontSize: 11),
                ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: _canRetry
                    ? OutlinedButton.icon(
                        onPressed: busy ? null : onRetry,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: home.brandTextColor,
                          minimumSize: const Size(48, 38),
                        ),
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('Retry'),
                      )
                    : FilledButton.icon(
                        onPressed: canSync ? onSyncCuts : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: home.actionCollageColor,
                          foregroundColor: home.actionIconColor,
                          minimumSize: const Size(48, 38),
                        ),
                        icon: syncing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.content_cut_rounded, size: 18),
                        label: Text(syncing ? 'Cutting…' : 'Cut on beat'),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.color});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                color: home.actionLabelColor,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: home.brandTextColor,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
