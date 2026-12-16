// Team / cloud drafts stub — local registry until backend sync lands.

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';

const _kTeamDraftsKey = 'clipcraft_team_draft_ids_v1';

/// Project ids marked as shared team drafts (local stub).
final teamDraftIdsProvider =
    StateNotifierProvider<TeamDraftIdsNotifier, List<String>>(
  TeamDraftIdsNotifier.new,
);

/// Mutates the local team-draft registry.
class TeamDraftIdsNotifier extends StateNotifier<List<String>> {
  TeamDraftIdsNotifier(this._ref) : super(const []) {
    _load();
  }

  final Ref _ref;

  void _load() {
    try {
      final raw = _ref.read(localStorageProvider).getString(_kTeamDraftsKey);
      if (raw == null || raw.isEmpty) return;
      state = raw.split(',').where((s) => s.trim().isNotEmpty).toList();
    } catch (_) {}
  }

  Future<void> _persist() async {
    try {
      await _ref
          .read(localStorageProvider)
          .saveString(_kTeamDraftsKey, state.join(','));
    } catch (_) {}
  }

  /// Marks [projectId] as a team draft.
  Future<void> share(String projectId) async {
    if (state.contains(projectId)) return;
    state = [...state, projectId];
    await _persist();
  }

  /// Removes [projectId] from the team list.
  Future<void> unshare(String projectId) async {
    state = [for (final id in state) if (id != projectId) id];
    await _persist();
  }
}
