import 'package:flutter_starter_kit/features/editor/utils/stabilize_clip_bake.dart';
import 'package:flutter_starter_kit/features/export/utils/pve_render_mapper.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Video Stabilize', () {
    test('JSON round-trips stabilize flag and cache path', () {
      const clip = VideoClip(
        id: 'c1',
        sourcePath: '/a.mp4',
        sourceDurationMs: 5000,
        stabilize: true,
        stabilizeCachePath: '/cache/stabilize_c1.mp4',
      );
      final restored = VideoClip.fromJson(clip.toJson());
      expect(restored.stabilize, isTrue);
      expect(restored.stabilizeCachePath, '/cache/stabilize_c1.mp4');
    });

    test('exportSourcePath prefers privacy blur over stabilize', () {
      VideoClip.registerValidCachePath('/blur.mp4');
      VideoClip.registerValidCachePath('/stable.mp4');
      const clip = VideoClip(
        id: 'c1',
        sourcePath: '/a.mp4',
        sourceDurationMs: 5000,
        privacyBlur: true,
        privacyBlurCachePath: '/blur.mp4',
        stabilize: true,
        stabilizeCachePath: '/stable.mp4',
      );
      expect(clip.exportSourcePath, '/blur.mp4');
    });

    test('exportSourcePath uses stabilize bake when blur is off', () {
      VideoClip.registerValidCachePath('/stable.mp4');
      const clip = VideoClip(
        id: 'c1',
        sourcePath: '/a.mp4',
        sourceDurationMs: 5000,
        stabilize: true,
        stabilizeCachePath: '/stable.mp4',
      );
      expect(clip.exportSourcePath, '/stable.mp4');
    });

    test('ffmpeg stabilize filter builds deshake fragment', () {
      expect(ffmpegStabilizeFilter(stabilize: false), isNull);
      expect(
        ffmpegStabilizeFilter(stabilize: true),
        'deshake=rx=64:ry=64',
      );
      expect(
        appendVideoStabilizeFilter('scale=1080:1920', stabilize: true),
        'scale=1080:1920,deshake=rx=64:ry=64',
      );
    });

    test('projectNeedsFfmpegExport when stabilize is on', () {
      final project = EditorProject.create(
        id: 'p1',
        name: 't',
        canvasPreset: CanvasPreset.portrait916,
      ).copyWith(
        videoClips: const [
          VideoClip(
            id: 'c1',
            sourcePath: '/a.mp4',
            sourceDurationMs: 3000,
            stabilize: true,
          ),
        ],
      );
      expect(projectNeedsFfmpegExport(project), isTrue);
    });
  });
}
