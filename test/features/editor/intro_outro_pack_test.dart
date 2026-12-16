import 'package:flutter_starter_kit/features/editor/models/intro_outro_pack.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('intro/outro packs', () {
    test('catalog has intros and outros', () {
      expect(
        kIntroOutroPacks.where((p) => p.kind == IntroOutroKind.intro),
        isNotEmpty,
      );
      expect(
        kIntroOutroPacks.where((p) => p.kind == IntroOutroKind.outro),
        isNotEmpty,
      );
    });

    test('intro packs start near timeline 0', () {
      final project = EditorProject.create(
        id: 'p1',
        name: 'Hook Test',
        canvasPreset: CanvasPreset.portrait916,
      ).copyWith(
        videoClips: [
          VideoClip(
            id: 'c1',
            sourcePath: '/v.mp4',
            sourceDurationMs: 10000,
            trimEndMs: 10000,
            timelineStartMs: 0,
          ),
        ],
      );
      final pack = kIntroOutroPacks.firstWhere((p) => p.id == 'reels_hook');
      final layers = pack.build(project);
      expect(layers, isNotEmpty);
      expect(layers.first.timelineStartMs, 0);
      expect(layers.first.text, contains('Hook Test'));
    });

    test('outro packs sit near the end', () {
      final project = EditorProject.create(
        id: 'p1',
        name: 'Brand',
        canvasPreset: CanvasPreset.portrait916,
      ).copyWith(
        videoClips: [
          VideoClip(
            id: 'c1',
            sourcePath: '/v.mp4',
            sourceDurationMs: 10000,
            trimEndMs: 10000,
            timelineStartMs: 0,
          ),
        ],
      );
      final pack = kIntroOutroPacks.firstWhere((p) => p.id == 'subscribe_end');
      final layers = pack.build(project);
      expect(layers, isNotEmpty);
      expect(layers.first.timelineStartMs, greaterThan(5000));
      expect(
        layers.first.timelineStartMs + layers.first.durationMs,
        lessThanOrEqualTo(project.timelineDurationMs + 50),
      );
    });
  });
}
