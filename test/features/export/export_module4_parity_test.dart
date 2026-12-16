import 'package:flutter_starter_kit/features/editor/utils/timeline_layout.dart';
import 'package:flutter_starter_kit/features/export/data/ffmpeg_export_repository.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_render_mapper.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/chroma_key_state.dart';
import 'package:flutter_starter_kit/features/projects/models/clip_filter_state.dart';
import 'package:flutter_starter_kit/features/projects/models/clip_keyframe.dart';
import 'package:flutter_starter_kit/features/projects/models/curve_point.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/pip_layer.dart';
import 'package:flutter_starter_kit/features/projects/models/preview_look.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

EditorProject _baseProject({
  ProjectCanvas? canvas,
  List<VideoClip>? clips,
  List<PipLayer> pipLayers = const [],
  PreviewLook look = const PreviewLook(),
}) {
  final now = DateTime.utc(2026, 1, 1);
  return EditorProject(
    id: 'p1',
    name: 'Test',
    canvas: canvas ?? ProjectCanvas.fromPreset(CanvasPreset.portrait916),
    createdAt: now,
    updatedAt: now,
    videoClips: clips ??
        const [
          VideoClip(id: 'c1', sourcePath: '/a.mp4', sourceDurationMs: 4000),
        ],
    pipLayers: pipLayers,
    look: look,
  );
}

void main() {
  group('projectNeedsFfmpegExport parity routing', () {
    test('returns false for plain PVE-compatible project', () {
      expect(projectNeedsFfmpegExport(_baseProject()), isFalse);
    });

    test('routes non-blur visual effects to FFmpeg', () {
      expect(
        projectNeedsFfmpegExport(
          _baseProject(look: const PreviewLook(visualEffect: 'glitch')),
        ),
        isTrue,
      );
      expect(
        projectNeedsFfmpegExport(
          _baseProject(look: const PreviewLook(visualEffect: 'blur')),
        ),
        isFalse,
      );
    });

    test('routes chroma key, curves, keyframes, opacity, and canvas zoom/pan', () {
      expect(
        projectNeedsFfmpegExport(
          _baseProject(
            clips: const [
              VideoClip(
                id: 'c1',
                sourcePath: '/a.mp4',
                sourceDurationMs: 3000,
                chromaKey: ChromaKeyState(enabled: true, keyColor: 0xFF00FF00),
              ),
            ],
          ),
        ),
        isTrue,
      );
      expect(
        projectNeedsFfmpegExport(
          _baseProject(
            clips: const [
              VideoClip(
                id: 'c1',
                sourcePath: '/a.mp4',
                sourceDurationMs: 3000,
                filter: ClipFilterState(
                  curvePoints: [
                    CurvePoint(0.0, 0.0),
                    CurvePoint(0.5, 0.75),
                    CurvePoint(1.0, 1.0),
                  ],
                ),
              ),
            ],
          ),
        ),
        isTrue,
      );
      expect(
        projectNeedsFfmpegExport(
          _baseProject(
            clips: const [
              VideoClip(
                id: 'c1',
                sourcePath: '/a.mp4',
                sourceDurationMs: 3000,
                keyframes: [ClipTransformKeyframe(timeMs: 0, opacity: 0.5)],
              ),
            ],
          ),
        ),
        isTrue,
      );
      expect(
        projectNeedsFfmpegExport(
          _baseProject(
            canvas: ProjectCanvas.fromPreset(CanvasPreset.portrait916)
                .copyWith(contentScale: 15),
          ),
        ),
        isTrue,
      );
    });

    test('routes multi-clip rotation and PiP + speed to FFmpeg', () {
      expect(
        projectNeedsFfmpegExport(
          _baseProject(
            clips: const [
              VideoClip(
                id: 'c1',
                sourcePath: '/a.mp4',
                sourceDurationMs: 3000,
                rotation: 90,
              ),
              VideoClip(id: 'c2', sourcePath: '/b.mp4', sourceDurationMs: 3000),
            ],
          ),
        ),
        isTrue,
      );
      expect(
        projectNeedsFfmpegExport(
          _baseProject(
            clips: const [
              VideoClip(
                id: 'c1',
                sourcePath: '/a.mp4',
                sourceDurationMs: 3000,
                speed: 2.0,
              ),
            ],
            pipLayers: const [
              PipLayer(
                id: 'pip1',
                sourcePath: '/pip.mp4',
                sourceDurationMs: 2000,
                durationMs: 2000,
                timelineStartMs: 0,
              ),
            ],
          ),
        ),
        isTrue,
      );
    });
  });

  test('buildDrawtextAlphaExpr scopes fade to text layer and handles short spans',
      () {
    final expr = FfmpegExportRepository.buildDrawtextAlphaExpr(
      baseOpacity: 0.8,
      inAnimation: 'fade',
      inAnimationDurationMs: 500,
      outAnimation: 'fade',
      outAnimationDurationMs: 500,
      startSec: 1.0,
      endSec: 1.2,
    );
    expect(expr, startsWith(":alpha='"));
    expect(expr, isNot(contains(',fade=')));
    expect(expr, contains('0.800*'));
  });

  test('clampTrimRange handles clips shorter than 500ms without throwing', () {
    const shortClip = VideoClip(
      id: 'short',
      sourcePath: '/s.mp4',
      sourceDurationMs: 300,
    );
    final range = clampTrimRange(clip: shortClip, startMs: 0, endMs: 300);
    expect(range.startMs, 0);
    expect(range.endMs, 300);
  });
}
