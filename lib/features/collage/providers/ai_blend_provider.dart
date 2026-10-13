// AI Blend is the exact same freestyle-canvas engine InShot itself uses —
// photos scattered on one canvas, each with the full per-item toolbar
// (Cutout/Outline/Border/Flip/Rotate/Crop/Replace/Delete) — confirmed
// against real InShot screenshots. The live session is a plain
// [FreestyleProject] via [freestyleProvider]; this file only adds AI
// Blend's own separate drafts list so it doesn't mix into Freestyle's.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/ai_blend_draft_repository.dart';

final aiBlendDraftRepositoryProvider = Provider<FreestyleDraftRepository>(
  (ref) => FreestyleDraftRepository(folderName: 'ai_blend_drafts'),
);

/// Id of the draft file the current AI Blend session is autosaving over.
final activeAiBlendDraftIdProvider = StateProvider<String?>((ref) => null);
