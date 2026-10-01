import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_starter_kit/features/editor/providers/editor_history_provider.dart';
import 'package:flutter_starter_kit/features/projects/models/canvas_preset.dart';
import 'package:flutter_starter_kit/features/projects/models/editor_project.dart';
import 'package:flutter_test/flutter_test.dart';

EditorProject project(String name) {
  final at = DateTime.utc(2024);
  return EditorProject(
    id: 'p1',
    name: name,
    canvas: ProjectCanvas.fromPreset(CanvasPreset.portrait916),
    createdAt: at,
    updatedAt: at,
  );
}

void main() {
  late ProviderContainer container;

  setUp(() => container = ProviderContainer());
  tearDown(() => container.dispose());

  EditorHistoryNotifier notifier() =>
      container.read(editorHistoryProvider('p1').notifier);

  EditorHistoryState read() => container.read(editorHistoryProvider('p1'));

  // Pushes spaced far enough apart to count as separate user actions.
  DateTime spaced(int step) =>
      DateTime.utc(2024).add(kHistoryCoalesceWindow * (step + 1));

  group('coverage', () {
    test('starts with nothing to undo or redo', () {
      expect(read().canUndo, isFalse);
      expect(read().canRedo, isFalse);
    });

    test('one edit makes undo available', () {
      notifier().pushUndo(project('a'), at: spaced(0));
      expect(read().canUndo, isTrue);
      expect(read().canRedo, isFalse);
    });

    test('caps the stack instead of growing without bound', () {
      for (var i = 0; i < 60; i++) {
        notifier().pushUndo(project('edit$i'), at: spaced(i));
      }
      expect(read().undoStack.length, 50);
      // The oldest entries are the ones dropped.
      expect(read().undoStack.first.name, 'edit10');
      expect(read().undoStack.last.name, 'edit59');
    });
  });

  group('coalescing', () {
    test('a burst of writes collapses into one undo step', () {
      final start = spaced(0);
      notifier().pushUndo(project('before-drag'), at: start);
      for (var i = 1; i < 20; i++) {
        notifier().pushUndo(
          project('mid-drag-$i'),
          at: start.add(Duration(milliseconds: 30 * i)),
        );
      }

      expect(read().undoStack.length, 1);
      expect(read().undoStack.single.name, 'before-drag');
    });

    test('writes spaced beyond the window stay separate', () {
      notifier().pushUndo(project('a'), at: spaced(0));
      notifier().pushUndo(project('b'), at: spaced(1));
      expect(read().undoStack.length, 2);
    });

    test('the first write is never swallowed', () {
      notifier().pushUndo(project('a'), at: DateTime.utc(2024));
      expect(read().undoStack.length, 1);
    });

    test('a coalesced write still invalidates the redo branch', () {
      final start = spaced(0);
      notifier().pushUndo(project('a'), at: start);
      notifier().popUndo();
      notifier().afterUndo(project('current'));
      expect(read().canRedo, isTrue);

      notifier().pushUndo(project('b'), at: spaced(1));
      notifier().pushUndo(
        project('c'),
        at: spaced(1).add(const Duration(milliseconds: 30)),
      );

      expect(read().canRedo, isFalse);
    });
  });

  group('undo / redo round trip', () {
    test('undo then redo returns to the newer state', () {
      notifier().pushUndo(project('v1'), at: spaced(0));

      final restored = notifier().popUndo();
      expect(restored?.name, 'v1');
      notifier().afterUndo(project('v2'));

      expect(read().canUndo, isFalse);
      expect(read().canRedo, isTrue);

      final redone = notifier().popRedo();
      expect(redone?.name, 'v2');
      notifier().afterRedo(project('v1'));

      expect(read().canUndo, isTrue);
      expect(read().canRedo, isFalse);
    });

    test('two edits can be undone one after the other', () {
      notifier().pushUndo(project('v1'), at: spaced(0));
      notifier().pushUndo(project('v2'), at: spaced(1));

      expect(notifier().popUndo()?.name, 'v2');
      notifier().afterUndo(project('v3'));
      expect(notifier().popUndo()?.name, 'v1');
      notifier().afterUndo(project('v2'));

      expect(read().canUndo, isFalse);
      expect(read().redoStack.length, 2);
    });

    test('two redos in a row both work', () {
      notifier().pushUndo(project('v1'), at: spaced(0));
      notifier().pushUndo(project('v2'), at: spaced(1));

      notifier().popUndo();
      notifier().afterUndo(project('v3'));
      notifier().popUndo();
      notifier().afterUndo(project('v2'));
      expect(read().redoStack.length, 2);

      expect(notifier().popRedo()?.name, 'v2');
      notifier().afterRedo(project('v1'));
      // The second redo must survive the first one.
      expect(read().canRedo, isTrue);
      expect(notifier().popRedo()?.name, 'v3');
      notifier().afterRedo(project('v2'));

      expect(read().canRedo, isFalse);
      expect(read().undoStack.length, 2);
    });

    test('an edit after undo drops the redo branch', () {
      notifier().pushUndo(project('v1'), at: spaced(0));
      notifier().popUndo();
      notifier().afterUndo(project('v2'));
      expect(read().canRedo, isTrue);

      notifier().pushUndo(project('v3'), at: spaced(5));

      expect(read().canRedo, isFalse);
      expect(read().canUndo, isTrue);
    });

    test('an edit right after undo is not coalesced away', () {
      final start = spaced(0);
      notifier().pushUndo(project('v1'), at: start);
      notifier().popUndo();
      notifier().afterUndo(project('v2'));
      expect(read().canUndo, isFalse);

      // Immediately after undo, well inside the coalesce window.
      notifier().pushUndo(
        project('v3'),
        at: start.add(const Duration(milliseconds: 30)),
      );

      expect(read().canUndo, isTrue);
      expect(read().undoStack.single.name, 'v3');
    });

    test('history is kept per project', () {
      notifier().pushUndo(project('v1'), at: spaced(0));
      expect(container.read(editorHistoryProvider('other')).canUndo, isFalse);
    });
  });
}
