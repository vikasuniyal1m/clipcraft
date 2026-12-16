import 'dart:io';

import 'package:flutter_starter_kit/core/services/cache_cleanup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late Directory cacheDir;
  late Directory tempDir;
  late Directory docsDir;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('cache_cleanup_test_');
    cacheDir = Directory(p.join(root.path, 'cache'))..createSync();
    tempDir = Directory(p.join(root.path, 'tmp'))..createSync();
    docsDir = Directory(p.join(root.path, 'docs'))..createSync();
  });

  tearDown(() async {
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  test('pruneAppTempCaches removes stale caches and preserves recent ones',
      () async {
    final oldTime = DateTime.now().subtract(const Duration(days: 3));

    // Stale export in cache/editor_exports
    final staleExport = File(p.join(cacheDir.path, 'editor_exports', 'p1', 'run_old', 'old.mp4'))
      ..createSync(recursive: true)
      ..writeAsStringSync('old');
    await staleExport.setLastModified(oldTime);

    // Recent export in cache/editor_exports
    final freshExport = File(p.join(cacheDir.path, 'editor_exports', 'p1', 'run_new', 'new.mp4'))
      ..createSync(recursive: true)
      ..writeAsStringSync('new');

    // Stale legacy export in docs/editor_exports
    final legacyExport = File(p.join(docsDir.path, 'editor_exports', 'p1', 'run_legacy', 'legacy.mp4'))
      ..createSync(recursive: true)
      ..writeAsStringSync('legacy');
    await legacyExport.setLastModified(oldTime);

    // Stale STT bake in cache/editor_stt
    final staleStt = File(p.join(cacheDir.path, 'editor_stt', 'p1', 'audio.wav'))
      ..createSync(recursive: true)
      ..writeAsStringSync('wav');
    await staleStt.setLastModified(oldTime);

    // Stale temp artifacts
    final staleClipkit = File(p.join(tempDir.path, 'clipkit_cutout_old.png'))
      ..writeAsStringSync('png');
    await staleClipkit.setLastModified(oldTime);
    final staleWf = File(p.join(tempDir.path, 'wf_clip1.raw'))
      ..writeAsStringSync('pcm');
    await staleWf.setLastModified(oldTime);
    final freshClipkit = File(p.join(tempDir.path, 'clipkit_cutout_new.png'))
      ..writeAsStringSync('png');
    final unrelatedTemp = File(p.join(tempDir.path, 'other_file.txt'))
      ..writeAsStringSync('keep');
    await unrelatedTemp.setLastModified(oldTime);

    await pruneAppTempCaches(
      maxAge: const Duration(hours: 24),
      cacheDirOverride: cacheDir,
      tempDirOverride: tempDir,
      legacyDocsDirOverride: docsDir,
    );

    expect(staleExport.existsSync(), isFalse);
    expect(freshExport.existsSync(), isTrue);
    expect(legacyExport.existsSync(), isFalse);
    expect(staleStt.existsSync(), isFalse);
    expect(staleClipkit.existsSync(), isFalse);
    expect(staleWf.existsSync(), isFalse);
    expect(freshClipkit.existsSync(), isTrue);
    expect(unrelatedTemp.existsSync(), isTrue);
  });
}
