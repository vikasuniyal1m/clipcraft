import 'package:flutter_starter_kit/features/export/utils/chroma_key_export.dart';
import 'package:flutter_starter_kit/features/projects/models/chroma_key_state.dart';
import 'package:flutter_starter_kit/features/projects/models/pip_layer.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ffmpegHexColor', () {
    test('drops alpha and pads to six digits', () {
      expect(ffmpegHexColor(0xFF00B140), '0x00B140');
      expect(ffmpegHexColor(0xFF000000), '0x000000');
      expect(ffmpegHexColor(0xFFFFFFFF), '0xFFFFFF');
    });
  });

  group('buildChromaKeyAlphaFilter', () {
    test('is null when the key is off', () {
      expect(buildChromaKeyAlphaFilter(null), isNull);
      expect(buildChromaKeyAlphaFilter(const ChromaKeyState()), isNull);
    });

    test('keys to rgba with the configured colour and tolerances', () {
      final filter = buildChromaKeyAlphaFilter(
        const ChromaKeyState(
          enabled: true,
          keyColor: 0xFF00B140,
          similarity: 0.42,
          blend: 0.2,
        ),
      );
      expect(filter, 'format=rgba,colorkey=0x00B140:0.420:0.200');
    });

    test('clamps tolerances into the range ffmpeg accepts', () {
      final filter = buildChromaKeyAlphaFilter(
        const ChromaKeyState(enabled: true, similarity: 5, blend: -3),
      );
      expect(filter, contains(':1.000:0.000'));
    });
  });

  group('buildChromaKeyFlattenFilter', () {
    test('is null when the key is off', () {
      expect(buildChromaKeyFlattenFilter(const ChromaKeyState()), isNull);
    });

    test('splits, fills and overlays so no alpha reaches the encoder', () {
      final filter = buildChromaKeyFlattenFilter(
        const ChromaKeyState(
          enabled: true,
          keyColor: 0xFF00B140,
          fill: ChromaFill.color,
          fillColor: 0xFF112233,
        ),
      )!;

      expect(filter, startsWith('split[ckbg][ckfg]'));
      expect(filter, contains('drawbox=x=0:y=0:w=iw:h=ih:color=0x112233:t=fill'));
      expect(filter, contains('colorkey=0x00B140'));
      expect(filter, contains('[ckbase][ckcut]overlay=0:0'));
      expect(filter, endsWith('format=yuv420p'));
    });

    test('every label it opens is consumed', () {
      final filter = buildChromaKeyFlattenFilter(
        const ChromaKeyState(enabled: true),
      )!;
      for (final label in ['ckbg', 'ckfg', 'ckbase', 'ckcut']) {
        expect(
          '[$label]'.allMatches(filter).length,
          2,
          reason: '$label should be written once and read once',
        );
      }
    });
  });

  group('prependClipChromaKeyFilter', () {
    test('returns the chain untouched when the key is off', () {
      expect(
        prependClipChromaKeyFilter('scale=100:100', const ChromaKeyState()),
        'scale=100:100',
      );
    });

    test('runs the key before the scale/pad chain', () {
      final chain = prependClipChromaKeyFilter(
        'scale=100:100',
        const ChromaKeyState(enabled: true),
      );
      expect(chain.indexOf('colorkey'), lessThan(chain.indexOf('scale=100')));
      expect(chain, endsWith(',scale=100:100'));
    });
  });

  group('persistence', () {
    test('clip keeps its chroma key across a JSON round trip', () {
      const clip = VideoClip(
        id: 'a',
        sourcePath: '/tmp/a.mp4',
        sourceDurationMs: 1000,
        chromaKey: ChromaKeyState(
          enabled: true,
          keyColor: 0xFF0047BB,
          similarity: 0.5,
          blend: 0.25,
          fill: ChromaFill.color,
          fillColor: 0xFFFFFFFF,
        ),
      );

      final restored = VideoClip.fromJson(clip.toJson());
      expect(restored.chromaKey, clip.chromaKey);
    });

    test('clip without a key writes no chroma payload', () {
      const clip = VideoClip(
        id: 'a',
        sourcePath: '/tmp/a.mp4',
        sourceDurationMs: 1000,
      );
      expect(clip.toJson().containsKey('chromaKey'), isFalse);
      expect(VideoClip.fromJson(clip.toJson()).chromaKey, ChromaKeyState.off);
    });

    test('pip layer keeps its chroma key across a JSON round trip', () {
      const layer = PipLayer(
        id: 'p',
        sourcePath: '/tmp/p.mp4',
        sourceDurationMs: 1000,
        chromaKey: ChromaKeyState(enabled: true, similarity: 0.4),
      );

      final restored = PipLayer.fromJson(layer.toJson());
      expect(restored.chromaKey, layer.chromaKey);
    });

    test('unknown fill name falls back to transparent', () {
      final state = ChromaKeyState.fromJson(const {
        'enabled': true,
        'fill': 'nonsense',
      });
      expect(state.fill, ChromaFill.transparent);
    });
  });
}
