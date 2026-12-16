// One-tap AutoCut / viral timeline templates.

import 'intro_outro_pack.dart';

/// Steps a viral / AutoCut template may run.
enum ViralTemplateStep {
  /// Remove silence (AI Cut).
  aiCut,

  /// Keep highlight reel (~target seconds).
  highlightReel,

  /// Apply intro pack by id.
  intro,

  /// Apply outro pack by id.
  outro,
}

/// A canned edit recipe (AutoCut-from-template / viral templates).
class ViralEditTemplate {
  /// Creates a template.
  const ViralEditTemplate({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.steps,
    this.introPackId,
    this.outroPackId,
    this.highlightTargetSec = 30,
  });

  final String id;
  final String label;
  final String subtitle;
  final List<ViralTemplateStep> steps;
  final String? introPackId;
  final String? outroPackId;
  final int highlightTargetSec;
}

/// Built-in viral / AutoCut templates.
const List<ViralEditTemplate> kViralEditTemplates = [
  ViralEditTemplate(
    id: 'talking_head_clean',
    label: 'Talking Head',
    subtitle: 'Cut silence → hook intro',
    steps: [ViralTemplateStep.aiCut, ViralTemplateStep.intro],
    introPackId: 'reels_hook',
  ),
  ViralEditTemplate(
    id: 'highlight_reel_pack',
    label: 'Highlight Reel',
    subtitle: 'Best moments + subscribe end',
    steps: [ViralTemplateStep.highlightReel, ViralTemplateStep.outro],
    outroPackId: 'subscribe_end',
    highlightTargetSec: 28,
  ),
  ViralEditTemplate(
    id: 'reels_full',
    label: 'Reels Full',
    subtitle: 'Cut → hook → logo end',
    steps: [
      ViralTemplateStep.aiCut,
      ViralTemplateStep.intro,
      ViralTemplateStep.outro,
    ],
    introPackId: 'reels_hook',
    outroPackId: 'logo_end',
  ),
  ViralEditTemplate(
    id: 'title_story',
    label: 'Title Story',
    subtitle: 'Title card open + brand end',
    steps: [ViralTemplateStep.intro, ViralTemplateStep.outro],
    introPackId: 'title_card',
    outroPackId: 'logo_end',
  ),
];

/// Resolves an intro/outro pack id from [kIntroOutroPacks].
IntroOutroPack? introOutroPackById(String? id) {
  if (id == null || id.isEmpty) return null;
  for (final pack in kIntroOutroPacks) {
    if (pack.id == id) return pack;
  }
  return null;
}
