import 'package:flutter/material.dart';
import 'package:flutter_starter_kit/core/theme/editor_home_theme.dart';
import 'package:flutter_starter_kit/features/editor/widgets/editor_chroma_panel.dart';
import 'package:flutter_starter_kit/features/projects/models/chroma_key_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpPanel(
    WidgetTester tester, {
    required ChromaKeyState value,
    bool showFillColor = false,
    ValueChanged<ChromaKeyState>? onCommitted,
    double height = 400,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(extensions: const [EditorHomeTheme.dark]),
        home: Scaffold(
          body: SizedBox(
            height: height,
            child: EditorChromaPanel(
              value: value,
              showFillColor: showFillColor,
              onChanged: (_) {},
              onCommitted: onCommitted ?? (_) {},
              onBack: () {},
              onConfirm: () {},
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('renders without overflow when the key is off', (tester) async {
    await pumpPanel(tester, value: const ChromaKeyState());
    expect(tester.takeException(), isNull);
    expect(find.text('Remove background'), findsOneWidget);
  });

  testWidgets('renders without overflow in a squeezed dock', (tester) async {
    await pumpPanel(
      tester,
      value: const ChromaKeyState(enabled: true),
      showFillColor: true,
      height: 150,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('fill swatches only show for clips', (tester) async {
    await pumpPanel(tester, value: const ChromaKeyState(enabled: true));
    expect(find.text('Fill'), findsNothing);

    await pumpPanel(
      tester,
      value: const ChromaKeyState(enabled: true),
      showFillColor: true,
    );
    expect(find.text('Fill'), findsOneWidget);
  });

  testWidgets('toggling the switch commits an enabled state', (tester) async {
    ChromaKeyState? committed;
    await pumpPanel(
      tester,
      value: const ChromaKeyState(),
      onCommitted: (next) => committed = next,
    );

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(committed?.enabled, isTrue);
  });

  testWidgets('controls are inert while the key is off', (tester) async {
    ChromaKeyState? committed;
    await pumpPanel(
      tester,
      value: const ChromaKeyState(),
      onCommitted: (next) => committed = next,
    );

    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Blue',
      ),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();

    expect(committed, isNull);
  });

  testWidgets('picking a preset commits that key colour', (tester) async {
    ChromaKeyState? committed;
    await pumpPanel(
      tester,
      value: const ChromaKeyState(enabled: true),
      onCommitted: (next) => committed = next,
    );

    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'Blue',
      ),
    );
    await tester.pumpAndSettle();

    expect(committed?.keyColor, 0xFF0047BB);
  });
}
