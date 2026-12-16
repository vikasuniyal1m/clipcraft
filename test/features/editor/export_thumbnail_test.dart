import 'package:flutter_starter_kit/features/editor/utils/export_thumbnail.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('cover thumbnail source', () {
    test('maps playhead into main-lane clip source time', () {
      final project = EditorProject.create(
        id: 'p1',
        name: 't',
        canvasPreset: CanvasPreset.portrait916,
      ).copyWith(
        videoClips: [
          const VideoClip(
            id: 'c1',
            sourcePath: '/a.mp4',
            sourceDurationMs: 8000,
            trimStartMs: 1000,
            trimEndMs: 5000,
            timelineStartMs: 0,
          ),
        ],
      );
      final hit = coverSourceAtPlayhead(project: project, timelineMs: 500);
      expect(hit, isNotNull);
      expect(hit!.clip.id, 'c1');
      // 500ms into visible window → source ~1500 with trimStart 1000 @ 1x.
      expect(hit.sourceMs, greaterThanOrEqualTo(1000));
      expect(hit.sourceMs, lessThan(5000));
    });

    test('returns null when project has no clips', () {
      final project = EditorProject.create(
        id: 'p1',
        name: 't',
        canvasPreset: CanvasPreset.portrait916,
      );
      expect(
        coverSourceAtPlayhead(project: project, timelineMs: 0),
        isNull,
      );
    });
  });
}
