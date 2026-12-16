import 'dart:io';

import 'package:flutter_starter_kit/core/api/api_result.dart';
import 'package:flutter_starter_kit/features/projects/data/project_repository.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDocs;
  late ProjectRepository repo;

  setUp(() async {
    tempDocs = await Directory.systemTemp.createTemp('project_repo_test_');
    repo = ProjectRepository(documentsDirectory: tempDocs);
  });

  tearDown(() async {
    if (tempDocs.existsSync()) {
      await tempDocs.delete(recursive: true);
    }
  });

  test('in-memory cache serves getProject and evicts on deleteProject',
      () async {
    final created = await repo.createProject(
      name: 'Cached Project',
      canvasPreset: CanvasPreset.portrait916,
    );
    expect(created, isA<Success>());
    final project = (created as Success).data;

    // Delete the underlying JSON file on disk; cached getProject still returns
    // the in-memory snapshot without hitting disk.
    final jsonFile = File(
      p.join(tempDocs.path, 'editor_projects', '${project.id}.json'),
    );
    expect(jsonFile.existsSync(), isTrue);
    await jsonFile.delete();

    final cached = await repo.getProject(project.id);
    expect(cached, isA<Success>());
    expect((cached as Success).data.name, 'Cached Project');

    // After clearing cache, disk miss returns NOT_FOUND.
    repo.clearCache();
    final miss = await repo.getProject(project.id);
    expect(miss, isA<Failure>());

    // Recreate, delete via repository, verify cache is evicted.
    await repo.saveProject(project);
    final del = await repo.deleteProject(project.id);
    expect(del, isA<Success>());
    final afterDelete = await repo.getProject(project.id);
    expect(afterDelete, isA<Failure>());
  });

  test('copyProject isolates media files so deleting original preserves copy',
      () async {
    final created = await repo.createProject(
      name: 'Original',
      canvasPreset: CanvasPreset.portrait916,
    );
    final original = (created as Success).data;

    // Seed owned media & thumbnail files for the original project.
    final mediaDir =
        Directory(p.join(tempDocs.path, 'editor_media', original.id));
    final thumbDir =
        Directory(p.join(tempDocs.path, 'editor_thumbs', original.id));
    await mediaDir.create(recursive: true);
    await thumbDir.create(recursive: true);

    final clipFile = File(p.join(mediaDir.path, 'clip1.mp4'));
    final thumbFile = File(p.join(thumbDir.path, 'thumb1.jpg'));
    await clipFile.writeAsString('video-bytes');
    await thumbFile.writeAsString('thumb-bytes');

    final withClip = original.copyWith(
      videoClips: [
        VideoClip(
          id: 'c1',
          sourcePath: clipFile.path,
          thumbnailPath: thumbFile.path,
          sourceDurationMs: 3000,
        ),
      ],
    );
    await repo.saveProject(withClip);

    // Duplicate the project.
    final copiedRes = await repo.copyProject(original.id);
    expect(copiedRes, isA<Success>());
    final copy = (copiedRes as Success).data;
    expect(copy.id, isNot(original.id));
    expect(copy.videoClips, hasLength(1));

    final copiedClipPath = copy.videoClips.first.sourcePath;
    final copiedThumbPath = copy.videoClips.first.thumbnailPath!;
    expect(copiedClipPath, contains(copy.id));
    expect(copiedThumbPath, contains(copy.id));
    expect(File(copiedClipPath).existsSync(), isTrue);
    expect(File(copiedThumbPath).existsSync(), isTrue);

    // Delete the original project — copied project's files must survive.
    final delRes = await repo.deleteProject(original.id);
    expect(delRes, isA<Success>());
    expect(clipFile.existsSync(), isFalse);
    expect(thumbFile.existsSync(), isFalse);

    expect(File(copiedClipPath).existsSync(), isTrue);
    expect(await File(copiedClipPath).readAsString(), 'video-bytes');
    expect(File(copiedThumbPath).existsSync(), isTrue);
    expect(await File(copiedThumbPath).readAsString(), 'thumb-bytes');
  });
}
