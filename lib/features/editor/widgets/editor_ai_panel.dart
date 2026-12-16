// AI tools strip — Auto Caption and AI Cut.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../models/caption_cue.dart';
import 'editor_tool_action_tile.dart';
import 'editor_tool_panel_shell.dart';

/// Actions offered by the AI tool.
enum EditorAiAction {
  /// Transcribe speech and lay subtitle text layers on the timeline.
  autoCaption,

  /// Detect silent gaps in the selected clip and cut them out.
  aiCut,

  /// Detect scene changes in the selected clip and split at each one.
  sceneCut,

  /// Detect audio volume-peak positions and split the clip at each one.
  beatSync,

  /// Keep only the most "interesting" clips on the timeline, up to a
  /// target duration.
  highlightReel,

  /// Gemini: title, hashtags, description from captions.
  sharePack,

  /// Gemini: punchier caption wording.
  rewriteHooks,

  /// Gemini: translate captions to the selected language chip.
  translateCaptions,

  /// ElevenLabs: TTS voiceover from captions.
  aiVoice,

  /// Gemini chat → picks an action for the user.
  assistantChat,

  /// One-tap AutoCut / viral edit templates.
  viralTemplate,

  /// Suggest next edit moves (cuts / text / music).
  shotSuggestions,

  /// Paste a script / topic → timed text beats.
  scriptToTimeline,

  /// Re-roll a viral / AutoCut variant.
  regenerateVariant,
}

/// Language choices for Auto Caption. `null` means auto-detect.
const List<({String? code, String label})> kCaptionLanguages = [
  (code: null, label: 'Auto'),
  (code: 'en', label: 'English'),
  (code: 'hi', label: 'Hindi'),
  (code: 'es', label: 'Spanish'),
  (code: 'fr', label: 'French'),
  (code: 'de', label: 'German'),
  (code: 'ar', label: 'Arabic'),
];

/// Inline AI panel under the preview.
class EditorAiPanel extends StatelessWidget {
  const EditorAiPanel({
    super.key,
    required this.onConfirm,
    required this.onAction,
    required this.languageCode,
    required this.onLanguageChanged,
    required this.captionStyle,
    required this.onCaptionStyleChanged,
    required this.onClearCaptions,
    this.captionCount = 0,
    this.busyAction,
    this.progress = 0,
    this.statusMessage,
    this.errorMessage,
    this.canAiCut = true,
    this.canAutoCaption = true,
    this.canLlm = false,
    this.canTts = false,
    this.onCancel,
    this.silenceDepth = 1,
    this.onSilenceDepthChanged,
    this.onViralTemplate,
  });

  final VoidCallback onConfirm;
  final ValueChanged<EditorAiAction> onAction;
  final VoidCallback? onCancel;

  /// 0 soft · 1 normal · 2 deep silence cuts.
  final int silenceDepth;
  final ValueChanged<int>? onSilenceDepthChanged;

  /// Applies a viral / AutoCut template by id.
  final ValueChanged<String>? onViralTemplate;

  /// ISO-639-1 hint for Auto Caption, or null for auto-detect.
  final String? languageCode;
  final ValueChanged<String?> onLanguageChanged;

  /// Look applied to generated captions.
  final CaptionStyle captionStyle;
  final ValueChanged<CaptionStyle> onCaptionStyleChanged;

  /// Deletes every generated caption from the timeline.
  final VoidCallback onClearCaptions;

  /// How many Auto Caption layers currently sit on the timeline.
  final int captionCount;

  /// Action currently running, or null when idle.
  final EditorAiAction? busyAction;
  final double progress;
  final String? statusMessage;
  final String? errorMessage;

  /// False when no clip is selected or the clip cannot be analysed.
  final bool canAiCut;

  /// False when the speech-to-text service is not configured.
  final bool canAutoCaption;

  /// False when Gemini LLM key is missing.
  final bool canLlm;

  /// False when ElevenLabs TTS key is missing.
  final bool canTts;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final busy = busyAction != null;

    return EditorToolPanelShell(
      title: 'AI',
      onConfirm: onConfirm,
      height: 300,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        // Status, progress and error lines appear and disappear as a run
        // proceeds, so let the body scroll instead of overflowing on short
        // screens.
        child: SingleChildScrollView(
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ChipRow(
              label: 'Language',
              busy: busy,
              children: [
                for (final option in kCaptionLanguages)
                  _chip(
                    context,
                    label: option.label,
                    selected: option.code == languageCode,
                    onTap: () => onLanguageChanged(option.code),
                    busy: busy,
                  ),
              ],
            ),
            const SizedBox(height: 6),
            _ChipRow(
              label: 'Style',
              busy: busy,
              children: [
                for (final style in CaptionStyle.values)
                  _chip(
                    context,
                    label: captionStyleLabel(style),
                    selected: style == captionStyle,
                    onTap: () => onCaptionStyleChanged(style),
                    busy: busy,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 84,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    SizedBox(
                      width: 110,
                      child: EditorToolActionTile(
                        label: captionCount > 0 ? 'Redo Captions' : 'Auto Caption',
                        icon: Icons.closed_caption_rounded,
                        color: home.actionPhotoColor,
                        iconSize: 42,
                        showAddBadge: false,
                        enabled: !busy && canAutoCaption,
                        selected: busyAction == EditorAiAction.autoCaption,
                        onTap: () => onAction(EditorAiAction.autoCaption),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: EditorToolActionTile(
                        label: 'AI Cut',
                        icon: Icons.auto_fix_high_rounded,
                        color: home.actionCollageColor,
                        iconSize: 42,
                        showAddBadge: false,
                        enabled: !busy && canAiCut,
                        selected: busyAction == EditorAiAction.aiCut,
                        onTap: () => onAction(EditorAiAction.aiCut),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: EditorToolActionTile(
                        label: 'Scene Cut',
                        icon: Icons.movie_filter_outlined,
                        color: home.actionVideoColor,
                        iconSize: 42,
                        showAddBadge: false,
                        enabled: !busy && canAiCut,
                        selected: busyAction == EditorAiAction.sceneCut,
                        onTap: () => onAction(EditorAiAction.sceneCut),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: EditorToolActionTile(
                        label: 'Beat Sync',
                        icon: Icons.graphic_eq_rounded,
                        color: const Color(0xFFEC4899),
                        iconSize: 42,
                        showAddBadge: false,
                        enabled: !busy && canAiCut,
                        selected: busyAction == EditorAiAction.beatSync,
                        onTap: () => onAction(EditorAiAction.beatSync),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: EditorToolActionTile(
                        label: 'Highlights',
                        icon: Icons.star_outline_rounded,
                        color: const Color(0xFFFBBF24),
                        iconSize: 42,
                        showAddBadge: false,
                        enabled: !busy && canAiCut,
                        selected: busyAction == EditorAiAction.highlightReel,
                        onTap: () => onAction(EditorAiAction.highlightReel),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: EditorToolActionTile(
                        label: 'Share Copy',
                        icon: Icons.tag_rounded,
                        color: const Color(0xFF22C55E),
                        iconSize: 42,
                        showAddBadge: false,
                        enabled: !busy && canLlm && captionCount > 0,
                        selected: busyAction == EditorAiAction.sharePack,
                        onTap: () => onAction(EditorAiAction.sharePack),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: EditorToolActionTile(
                        label: 'Rewrite',
                        icon: Icons.auto_fix_high_rounded,
                        color: const Color(0xFF8B5CF6),
                        iconSize: 42,
                        showAddBadge: false,
                        enabled: !busy && canLlm && captionCount > 0,
                        selected: busyAction == EditorAiAction.rewriteHooks,
                        onTap: () => onAction(EditorAiAction.rewriteHooks),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: EditorToolActionTile(
                        label: 'Translate',
                        icon: Icons.translate_rounded,
                        color: const Color(0xFF06B6D4),
                        iconSize: 42,
                        showAddBadge: false,
                        enabled: !busy &&
                            canLlm &&
                            captionCount > 0 &&
                            languageCode != null,
                        selected:
                            busyAction == EditorAiAction.translateCaptions,
                        onTap: () =>
                            onAction(EditorAiAction.translateCaptions),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: EditorToolActionTile(
                        label: 'AI Voice',
                        icon: Icons.record_voice_over_rounded,
                        color: const Color(0xFFF97316),
                        iconSize: 42,
                        showAddBadge: false,
                        enabled: !busy && canTts && captionCount > 0,
                        selected: busyAction == EditorAiAction.aiVoice,
                        onTap: () => onAction(EditorAiAction.aiVoice),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: EditorToolActionTile(
                        label: 'Templates',
                        icon: Icons.auto_awesome_motion_rounded,
                        color: const Color(0xFF14B8A6),
                        iconSize: 42,
                        showAddBadge: false,
                        enabled: !busy && canAiCut && onViralTemplate != null,
                        selected: busyAction == EditorAiAction.viralTemplate,
                        onTap: () => onAction(EditorAiAction.viralTemplate),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: EditorToolActionTile(
                        label: 'Shots',
                        icon: Icons.lightbulb_outline_rounded,
                        color: const Color(0xFFEAB308),
                        iconSize: 42,
                        showAddBadge: false,
                        enabled: !busy,
                        selected:
                            busyAction == EditorAiAction.shotSuggestions,
                        onTap: () => onAction(EditorAiAction.shotSuggestions),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: EditorToolActionTile(
                        label: 'Script',
                        icon: Icons.notes_rounded,
                        color: const Color(0xFF0EA5E9),
                        iconSize: 42,
                        showAddBadge: false,
                        enabled: !busy,
                        selected:
                            busyAction == EditorAiAction.scriptToTimeline,
                        onTap: () => onAction(EditorAiAction.scriptToTimeline),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: EditorToolActionTile(
                        label: 'Variants',
                        icon: Icons.casino_rounded,
                        color: const Color(0xFFA855F7),
                        iconSize: 42,
                        showAddBadge: false,
                        enabled: !busy && canAiCut,
                        selected:
                            busyAction == EditorAiAction.regenerateVariant,
                        onTap: () =>
                            onAction(EditorAiAction.regenerateVariant),
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: EditorToolActionTile(
                        label: 'Ask AI',
                        icon: Icons.chat_bubble_outline_rounded,
                        color: const Color(0xFF6366F1),
                        iconSize: 42,
                        showAddBadge: false,
                        // Ask AI works offline via keyword routing even when cloud LLM is unconfigured.
                        enabled: !busy,
                        selected: busyAction == EditorAiAction.assistantChat,
                        onTap: () => onAction(EditorAiAction.assistantChat),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (onSilenceDepthChanged != null) ...[
              const SizedBox(height: 6),
              _ChipRow(
                label: 'AI Cut depth',
                busy: busy,
                children: [
                  for (final option in const [
                    (0, 'Soft'),
                    (1, 'Normal'),
                    (2, 'Deep'),
                  ])
                    _chip(
                      context,
                      label: option.$2,
                      selected: silenceDepth == option.$1,
                      onTap: () => onSilenceDepthChanged!(option.$1),
                      busy: busy,
                    ),
                ],
              ),
            ],
            if (captionCount > 0) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(
                    Icons.closed_caption_rounded,
                    size: 14,
                    color: home.actionLabelColor,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      '$captionCount captions on timeline',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: home.actionLabelColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: busy ? null : onClearCaptions,
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 16),
                    label: const Text('Clear', style: TextStyle(fontSize: 11)),
                  ),
                ],
              ),
            ],
            if (busy) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: progress <= 0 ? null : progress.clamp(0.05, 1),
                      color: home.linkTextColor,
                      backgroundColor:
                          home.linkTextColor.withValues(alpha: 0.18),
                    ),
                  ),
                  if (onCancel != null) ...[
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: onCancel,
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(fontSize: 11),
                      ),
                    ),
                  ],
                ],
              ),
            ],
            if (!canAutoCaption && !busy) ...[
              const SizedBox(height: 6),
              Text(
                'Auto Caption needs a speech service key before it can run.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: home.actionLabelColor,
                  fontSize: 11,
                ),
              ),
            ],
            if (statusMessage != null && statusMessage!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                statusMessage!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: home.actionLabelColor,
                  fontSize: 11,
                ),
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
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
          ),
        ),
      ),
    );
  }

  Widget _chip(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
    required bool busy,
  }) {
    final home = context.editorHomeTheme;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: busy ? null : (_) => onTap(),
      selectedColor: home.linkTextColor,
      labelStyle: TextStyle(
        color: selected ? home.actionIconColor : home.actionLabelColor,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        fontSize: 11,
      ),
      backgroundColor: home.createCardColor,
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}

/// Caption label plus a horizontally scrolling row of choice chips.
class _ChipRow extends StatelessWidget {
  const _ChipRow({
    required this.label,
    required this.children,
    required this.busy,
  });

  final String label;
  final List<Widget> children;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 58,
          child: Text(
            label,
            style: TextStyle(
              color: home.actionLabelColor.withValues(alpha: busy ? 0.4 : 0.8),
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Expanded(
          child: SizedBox(
            height: 32,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: children.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) => Center(child: children[index]),
            ),
          ),
        ),
      ],
    );
  }
}
