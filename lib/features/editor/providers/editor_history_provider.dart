// Undo / redo stacks for editor project snapshots (per project id).

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../projects/models/editor_project.dart';

/// Undo/redo history for one editor session.
class EditorHistoryState {
  const EditorHistoryState({
    this.undoStack = const [],
    this.redoStack = const [],
  });

  final List<EditorProject> undoStack;
  final List<EditorProject> redoStack;

  bool get canUndo => undoStack.isNotEmpty;
  bool get canRedo => redoStack.isNotEmpty;

  EditorHistoryState copyWith({
    List<EditorProject>? undoStack,
    List<EditorProject>? redoStack,
  }) {
    return EditorHistoryState(
      undoStack: undoStack ?? this.undoStack,
      redoStack: redoStack ?? this.redoStack,
    );
  }
}

/// Longest burst of writes that still collapses into a single undo step.
///
/// Sliders and drags persist continuously while the finger is down, throttled
/// to roughly one write per 60ms. Without coalescing one drag becomes dozens of
/// entries and undo appears to do nothing, because each tap only rewinds a few
/// pixels of the same gesture. The window is kept short so two deliberate taps
/// on a button still land as two separate steps.
const Duration kHistoryCoalesceWindow = Duration(milliseconds: 400);

/// Manages undo/redo stacks for [projectId].
class EditorHistoryNotifier extends FamilyNotifier<EditorHistoryState, String> {
  static const _maxDepth = 50;

  DateTime? _lastPushAt;

  @override
  EditorHistoryState build(String projectId) => const EditorHistoryState();

  /// Records [snapshot] as the state to return to; clears the redo branch.
  ///
  /// A push that lands within [kHistoryCoalesceWindow] of the previous one is
  /// dropped, keeping the older snapshot. That is deliberate: the first
  /// snapshot of a burst is the state the user actually wants back.
  ///
  /// [at] exists so tests can drive the clock; production passes nothing.
  void pushUndo(EditorProject snapshot, {DateTime? at}) {
    final now = at ?? DateTime.now();
    final last = _lastPushAt;
    _lastPushAt = now;

    if (last != null &&
        state.undoStack.isNotEmpty &&
        now.difference(last) < kHistoryCoalesceWindow) {
      // Still the same gesture — keep the baseline, but the branch is stale.
      if (state.redoStack.isNotEmpty) {
        state = state.copyWith(redoStack: const []);
      }
      return;
    }

    state = EditorHistoryState(
      undoStack: _capped([...state.undoStack, snapshot]),
      redoStack: const [],
    );
  }

  List<EditorProject> _capped(List<EditorProject> stack) {
    if (stack.length > _maxDepth) stack.removeAt(0);
    return stack;
  }

  /// Pops the latest undo snapshot (caller persists it).
  EditorProject? popUndo() {
    if (state.undoStack.isEmpty) return null;
    final stack = [...state.undoStack];
    final snapshot = stack.removeLast();
    state = state.copyWith(undoStack: stack);
    return snapshot;
  }

  /// Records [snapshot] before redo is applied.
  void pushRedo(EditorProject snapshot) {
    state = state.copyWith(
      redoStack: _capped([...state.redoStack, snapshot]),
    );
  }

  /// Pops the latest redo snapshot (caller persists it).
  EditorProject? popRedo() {
    if (state.redoStack.isEmpty) return null;
    final stack = [...state.redoStack];
    final snapshot = stack.removeLast();
    state = state.copyWith(redoStack: stack);
    return snapshot;
  }

  /// After undo, park [current] on the redo stack.
  ///
  /// The next real edit must start a fresh burst, otherwise it would be
  /// coalesced into whatever gesture happened before the undo.
  void afterUndo(EditorProject current) {
    _lastPushAt = null;
    pushRedo(current);
  }

  /// After redo, park [current] on the undo stack.
  ///
  /// This deliberately does not go through [pushUndo]: that clears the redo
  /// branch, which would make a second consecutive redo impossible.
  void afterRedo(EditorProject current) {
    _lastPushAt = null;
    state = state.copyWith(
      undoStack: _capped([...state.undoStack, current]),
    );
  }
}

/// Per-project undo/redo history.
final editorHistoryProvider = NotifierProvider.family<
    EditorHistoryNotifier, EditorHistoryState, String>(
  EditorHistoryNotifier.new,
);
