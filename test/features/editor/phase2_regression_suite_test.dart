import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_starter_kit/core/ai/ai_env.dart';
import 'package:flutter_starter_kit/core/api/api_result.dart';
import 'package:flutter_starter_kit/core/theme/app_theme.dart';
import 'package:flutter_starter_kit/features/editor/providers/editor_action_provider.dart';
import 'package:flutter_starter_kit/features/editor/utils/timeline_layout.dart';
import 'package:flutter_starter_kit/features/export/data/ffmpeg_export_repository.dart';
import 'package:flutter_starter_kit/features/export/widgets/export_sheet.dart';
import 'package:flutter_starter_kit/features/projects/data/project_repository.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_starter_kit/features/projects/models/text_layer.dart';
import 'package:flutter_starter_kit/features/projects/models/video_clip.dart';
import 'package:flutter_starter_kit/features/projects/providers/projects_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('Module 1: serialized undo/redo queue preserves state after rapid edits',
      () async {
    final tempDocs = await Directory.systemTemp.createTemp('undo_queue_test_');
    addTearDown(() async {
      if (tempDocs.existsSync()) await tempDocs.delete(recursive: true);
    });

    final repo = ProjectRepository(documentsDirectory: tempDocs);
    final created = await repo.createProject(
      name: 'Queue Test',
      canvasPreset: CanvasPreset.portrait916,
    );
    final project = (created as Success<EditorProject>).data;

    final container = ProviderContainer(
      overrides: [
        projectRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);

    final actions = container.read(editorActionProvider.notifier);

    // Fire an edit and immediately queue undo + redo without awaiting in between.
    final editFuture = actions.updateCanvas(
      projectId: project.id,
      canvas: ProjectCanvas.fromPreset(CanvasPreset.square11),
    );
    final undoFuture = actions.undo(project.id);
    final redoFuture = actions.redo(project.id);

    expect(await editFuture, isTrue);
    expect(await undoFuture, isTrue);
    expect(await redoFuture, isTrue);

    final latest = await repo.getProject(project.id);
    expect(latest, isA<Success<EditorProject>>());
    expect(
      (latest as Success<EditorProject>).data.canvas.preset,
      CanvasPreset.square11,
    );
  });

  testWidgets('Modules 2 & 4: export sheet scrolls cleanly on compact viewport',
      (tester) async {
    tester.view.physicalSize = const Size(360, 520);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final now = DateTime.utc(2026, 1, 1);
    final project = EditorProject(
      id: 'compact-1',
      name: 'Compact Export',
      canvas: ProjectCanvas.fromPreset(CanvasPreset.portrait916),
      createdAt: now,
      updatedAt: now,
      videoClips: const [
        VideoClip(id: 'c1', sourcePath: '/v.mp4', sourceDurationMs: 3000),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => Center(
                child: ElevatedButton(
                  onPressed: () => showEditorExportSheet(
                    context: context,
                    ref: ref,
                    project: project,
                  ),
                  child: const Text('Open Export'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Export'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Export video'), findsOneWidget);
    expect(find.byType(SingleChildScrollView), findsWidgets);
  });

  test('Module 3: reversed bake timeline mapping starts at 0 without trim shift',
      () async {
    final dir = await Directory.systemTemp.createTemp('rev_map_test_');
    addTearDown(() async {
      if (dir.existsSync()) await dir.delete(recursive: true);
    });
    final revFile = File(p.join(dir.path, 'rev.mp4'))
      ..writeAsBytesSync(List<int>.filled(2048, 1));
    VideoClip.registerValidCachePath(revFile.path);
    addTearDown(() => VideoClip.invalidateCachePath(revFile.path));

    final clip = VideoClip(
      id: 'c-rev',
      sourcePath: '/orig.mp4',
      sourceDurationMs: 5000,
      trimStartMs: 2000,
      trimEndMs: 4000,
      timelineStartMs: 1000,
      reversed: true,
      reversedCachePath: revFile.path,
    );

    expect(
      videoSourceToTimelineMs(clip: clip, sourceMs: 500),
      1500,
    );
  });

  test('Module 4: trimmed TextLayer timing and system font lookup are safe',
      () {
    const layer = TextLayer(
      id: 't1',
      text: 'Hello',
      timelineStartMs: 1000,
      durationMs: 3000,
      trimStartMs: 500,
      trimEndMs: 2500,
    );
    expect(layer.visibleDurationMs, 2000);
    expect(layer.timelineStartMs + layer.visibleDurationMs, 3000);

    final fontPath = FfmpegExportRepository.resolveSystemFontPath(emoji: false);
    if (fontPath != null) {
      expect(File(fontPath).existsSync(), isTrue);
    }
  });

  test('Module 5: AiEnv provides safe production defaults without bundled .env',
      () {
    dotenv.loadFromString(envString: '', isOptional: true);
    expect(AiEnv.llmModel, 'gemini-2.5-flash');
    expect(AiEnv.llmModel, isNot('gemini-3.5-flash'));
    expect(AiEnv.sttModel, isNotEmpty);
    expect(AiEnv.ttsModel, isNotEmpty);
  });
}
