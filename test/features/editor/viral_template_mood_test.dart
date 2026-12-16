import 'package:flutter_starter_kit/features/editor/models/viral_edit_template.dart';
import 'package:flutter_starter_kit/features/editor/utils/music_mood_match.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/preview_look.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('viral templates + mood match', () {
    test('catalog has auto-cut style packs', () {
      expect(kViralEditTemplates, isNotEmpty);
      expect(
        kViralEditTemplates.any((t) => t.steps.contains(ViralTemplateStep.aiCut)),
        isTrue,
      );
      expect(introOutroPackById('reels_hook'), isNotNull);
    });

    test('mood match picks cinematic for ken burns look', () {
      final project = EditorProject.create(
        id: 'p1',
        name: 't',
        canvasPreset: CanvasPreset.portrait916,
      ).copyWith(
        look: const PreviewLook(visualEffect: 'ken_burns'),
      );
      expect(suggestMusicMoodCategory(project), 'Cinematic');
      expect(songsForMood('Cinematic'), isNotEmpty);
    });
  });
}
