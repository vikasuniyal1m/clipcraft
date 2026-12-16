// Voice Effect — CHARACTER + HOT packs (InShot-style).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../models/voice_effect_catalog.dart';
import 'editor_tool_action_tile.dart';
import 'editor_tool_panel_shell.dart';

/// Preset picker with CHARACTER / HOT tabs and Apply-to-all toggle.
class EditorVoiceEffectPanel extends StatelessWidget {
  const EditorVoiceEffectPanel({
    super.key,
    required this.selectedId,
    required this.applyToAll,
    required this.onApplyToAllChanged,
    required this.onPresetSelected,
    required this.onConfirm,
    required this.onBack,
  });

  final String selectedId;
  final bool applyToAll;
  final ValueChanged<bool> onApplyToAllChanged;
  final ValueChanged<VoiceEffectPreset> onPresetSelected;
  final VoidCallback onConfirm;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final selected = voiceEffectById(selectedId);

    return EditorToolPanelShell(
      title: 'Voice Effect',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 220,
      child: DefaultTabController(
        length: 2,
        initialIndex: selected.pack == 'hot' ? 1 : 0,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Apply to all clips',
                      style: TextStyle(
                        color: home.brandTextColor.withValues(alpha: 0.8),
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Switch.adaptive(
                    value: applyToAll,
                    activeThumbColor: home.linkTextColor,
                    onChanged: onApplyToAllChanged,
                  ),
                ],
              ),
              TabBar(
                labelColor: home.brandTextColor,
                unselectedLabelColor:
                    home.brandTextColor.withValues(alpha: 0.5),
                indicatorColor: home.linkTextColor,
                labelStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
                tabs: const [
                  Tab(text: 'CHARACTER', height: 32),
                  Tab(text: 'HOT', height: 32),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: TabBarView(
                  children: [
                    _PresetRow(
                      presets: kVoiceEffectCharacter,
                      selectedId: selectedId,
                      onSelected: onPresetSelected,
                      color: home.actionVideoColor,
                    ),
                    _PresetRow(
                      presets: kVoiceEffectHot,
                      selectedId: selectedId,
                      onSelected: onPresetSelected,
                      color: home.actionPhotoColor,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PresetRow extends StatelessWidget {
  const _PresetRow({
    required this.presets,
    required this.selectedId,
    required this.onSelected,
    required this.color,
  });

  final List<VoiceEffectPreset> presets;
  final String selectedId;
  final ValueChanged<VoiceEffectPreset> onSelected;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: presets.length,
      separatorBuilder: (_, _) => const SizedBox(width: 2),
      itemBuilder: (context, index) {
        final preset = presets[index];
        return SizedBox(
          width: 76,
          child: EditorToolActionTile(
            label: preset.label,
            icon: switch (preset.id) {
              'none' => Icons.do_not_disturb_alt_outlined,
              'robot' => Icons.smart_toy_outlined,
              'echo' => Icons.graphic_eq_rounded,
              'telephone' => Icons.phone_in_talk_outlined,
              'megaphone' => Icons.campaign_outlined,
              'radio' => Icons.radio_outlined,
              'heart' => Icons.favorite_border,
              'diva' => Icons.mic_external_on_outlined,
              'zombie' => Icons.coronavirus_outlined,
              'alien' => Icons.language_rounded,
              'deep' => Icons.arrow_downward_rounded,
              _ => Icons.record_voice_over_outlined,
            },
            color: color,
            iconSize: 34,
            showAddBadge: false,
            selected: preset.id == selectedId,
            onTap: () => onSelected(preset),
          ),
        );
      },
    );
  }
}
