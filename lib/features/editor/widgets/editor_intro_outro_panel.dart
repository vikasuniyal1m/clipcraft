// One-tap intro / outro pack picker.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../models/intro_outro_pack.dart';
import 'editor_tool_panel_shell.dart';

/// Inline pack browser under the Text tool.
class EditorIntroOutroPanel extends StatelessWidget {
  /// Creates the intro/outro pack panel.
  const EditorIntroOutroPanel({
    super.key,
    required this.onConfirm,
    required this.onBack,
    required this.onApply,
    this.busy = false,
  });

  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final ValueChanged<IntroOutroPack> onApply;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final intros =
        kIntroOutroPacks.where((p) => p.kind == IntroOutroKind.intro).toList();
    final outros =
        kIntroOutroPacks.where((p) => p.kind == IntroOutroKind.outro).toList();

    return EditorToolPanelShell(
      title: 'Intro / Outro',
      onBack: onBack,
      onConfirm: onConfirm,
      height: 248,
      child: AbsorbPointer(
        absorbing: busy,
        child: Opacity(
          opacity: busy ? 0.55 : 1,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            children: [
              Text(
                'Intro',
                style: TextStyle(
                  color: home.actionLabelColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 72,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: intros.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) =>
                      _PackTile(pack: intros[index], onTap: onApply),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Outro',
                style: TextStyle(
                  color: home.actionLabelColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 72,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: outros.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) =>
                      _PackTile(pack: outros[index], onTap: onApply),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PackTile extends StatelessWidget {
  const _PackTile({required this.pack, required this.onTap});

  final IntroOutroPack pack;
  final ValueChanged<IntroOutroPack> onTap;

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final accent = pack.kind == IntroOutroKind.intro
        ? home.actionVideoColor
        : home.actionCollageColor;

    return Material(
      color: home.createCardColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: () => onTap(pack),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 148,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accent.withValues(alpha: 0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                pack.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: home.brandTextColor,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                pack.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: home.actionLabelColor,
                  fontSize: 11,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
