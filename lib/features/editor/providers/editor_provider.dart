// Riverpod wiring for the editor feature.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_result.dart';
import '../../projects/models/editor_project.dart';
import '../../projects/providers/projects_provider.dart';
import '../data/i_media_import_repository.dart';
import '../data/i_music_import_repository.dart';
import '../data/media_import_repository.dart';
import '../data/music_import_repository.dart';
import '../models/trim_preview_range.dart';


/// Exposes [IMediaImportRepository].
final mediaImportRepositoryProvider = Provider<IMediaImportRepository>((ref) {
  return MediaImportRepository();
});

/// Exposes [IMusicImportRepository].
final musicImportRepositoryProvider = Provider<IMusicImportRepository>((ref) {
  return const MusicImportRepository();
});


/// Live trim range while adjusting sliders (keyed by clip id).
final trimPreviewProvider =
    StateProvider.autoDispose.family<TrimPreviewRange?, String>(
  (ref, clipId) => null,
);

/// Loads a single [EditorProject] for the editor route.
final editorProjectProvider =
    FutureProvider.autoDispose.family<EditorProject, String>((ref, id) async {
  final result = await ref.read(projectRepositoryProvider).getProject(id);
  switch (result) {
    case Success(:final data):
      return data;
    case Failure(:final message, :final code):
      throw FailureException(message: message, code: code);
  }
});

/// Index of the clip selected in the timeline for [projectId].
final selectedClipIndexProvider =
    StateProvider.autoDispose.family<int, String>((ref, projectId) => 0);
