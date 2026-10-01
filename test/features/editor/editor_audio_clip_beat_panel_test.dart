import 'package:flutter/material.dart';
import 'package:flutter_starter_kit/core/theme/editor_home_theme.dart';
import 'package:flutter_starter_kit/features/editor/utils/beat_detect.dart';
import 'package:flutter_starter_kit/features/editor/widgets/editor_audio_clip_beat_panel.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _host(Widget child, {Size size = const Size(390, 260)}) {
  return MaterialApp(
    theme: ThemeData(extensions: const [EditorHomeTheme.dark]),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: size.width,
          height: size.height,
          child: child,
        ),
      ),
    ),
  );
}

EditorAudioClipBeatPanel _panel({
  BeatAnalysis? analysis,
  bool loading = false,
  bool syncing = false,
  int beatsInClip = 0,
  String? errorMessage,
  double sensitivity = 0.5,
  VoidCallback? onSyncCuts,
  VoidCallback? onRetry,
  ValueChanged<double>? onSensitivityCommit,
}) {
  return EditorAudioClipBeatPanel(
    onConfirm: () {},
    onBack: () {},
    sensitivity: sensitivity,
    onSensitivityPreview: (_) {},
    onSensitivityCommit: onSensitivityCommit ?? (_) {},
    onSyncCuts: onSyncCuts ?? () {},
    onRetry: onRetry ?? () {},
    analysis: analysis,
    loading: loading,
    syncing: syncing,
    beatsInClip: beatsInClip,
    errorMessage: errorMessage,
  );
}

const _analysis = BeatAnalysis(
  beatMs: [500, 1000, 1500],
  bpm: 119.6,
  durationMs: 2000,
);

void main() {
  group('EditorAudioClipBeatPanel rendering', () {
    testWidgets('shows rounded tempo and beat count', (tester) async {
      await tester.pumpWidget(
        _host(_panel(analysis: _analysis, beatsInClip: 3)),
      );

      expect(find.text('120 BPM'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows placeholders while loading', (tester) async {
      await tester.pumpWidget(_host(_panel(loading: true)));

      expect(find.text('…'), findsNWidgets(2));
      expect(find.text('Listening for beats…'), findsOneWidget);
    });

    testWidgets('shows a dash when no tempo could be found', (tester) async {
      await tester.pumpWidget(_host(_panel(analysis: BeatAnalysis.empty)));

      expect(find.text('—'), findsOneWidget);
    });

    testWidgets('prefers the error message over the hint', (tester) async {
      await tester.pumpWidget(
        _host(_panel(errorMessage: 'Could not read this audio.')),
      );

      expect(find.text('Could not read this audio.'), findsOneWidget);
      expect(find.textContaining('sensitivity'), findsNothing);
    });
  });

  group('EditorAudioClipBeatPanel explains why there are no beats', () {
    Future<void> pumpWithStatus(
      WidgetTester tester,
      BeatDetectionStatus status,
    ) {
      return tester.pumpWidget(
        _host(
          _panel(
            analysis: BeatAnalysis(
              beatMs: const [],
              bpm: 0,
              durationMs: 5000,
              status: status,
            ),
          ),
        ),
      );
    }

    testWidgets('blames unreadable audio, not the user', (tester) async {
      await pumpWithStatus(tester, BeatDetectionStatus.noAudio);
      expect(find.textContaining('No audio could be read'), findsOneWidget);
    });

    testWidgets('says the track is silent', (tester) async {
      await pumpWithStatus(tester, BeatDetectionStatus.silent);
      expect(find.textContaining('silent'), findsOneWidget);
    });

    testWidgets('points at the sensitivity slider when nothing stood out',
        (tester) async {
      await pumpWithStatus(tester, BeatDetectionStatus.noBeats);
      expect(find.textContaining('sensitivity'), findsOneWidget);
    });

    testWidgets('suggests widening the trim when beats sit outside the clip',
        (tester) async {
      await pumpWithStatus(tester, BeatDetectionStatus.ok);
      expect(find.textContaining('trim'), findsOneWidget);
    });

    testWidgets('says it gave up rather than spinning forever',
        (tester) async {
      await pumpWithStatus(tester, BeatDetectionStatus.timedOut);
      expect(find.textContaining('took too long'), findsOneWidget);
      expect(find.text('Listening for beats…'), findsNothing);
    });

    testWidgets('offers retry for failures a second try could fix',
        (tester) async {
      for (final status in [
        BeatDetectionStatus.timedOut,
        BeatDetectionStatus.noAudio,
      ]) {
        await pumpWithStatus(tester, status);
        expect(find.text('Retry'), findsOneWidget, reason: '$status');
      }
    });

    testWidgets('hides retry when the audio was read fine', (tester) async {
      for (final status in [
        BeatDetectionStatus.silent,
        BeatDetectionStatus.noBeats,
        BeatDetectionStatus.ok,
      ]) {
        await pumpWithStatus(tester, status);
        expect(find.text('Retry'), findsNothing, reason: '$status');
      }
    });

    testWidgets('retry button fires its callback', (tester) async {
      var retried = false;
      await tester.pumpWidget(
        _host(
          _panel(
            analysis: BeatAnalysis.empty,
            onRetry: () => retried = true,
          ),
        ),
      );

      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(retried, isTrue);
    });

    testWidgets('each status gives a different explanation', (tester) async {
      final seen = <String>{};
      for (final status in BeatDetectionStatus.values) {
        await pumpWithStatus(tester, status);
        seen.add(
          tester
              .widgetList<Text>(find.byType(Text))
              .map((t) => t.data ?? '')
              .firstWhere((text) => text.length > 20),
        );
      }
      expect(seen, hasLength(BeatDetectionStatus.values.length));
    });

    testWidgets('fits a short dock without overflowing', (tester) async {
      await tester.pumpWidget(
        _host(
          _panel(analysis: _analysis, beatsInClip: 3),
          size: const Size(320, 200),
        ),
      );

      expect(tester.takeException(), isNull);
    });
  });

  group('EditorAudioClipBeatPanel interaction', () {
    testWidgets('cut button is disabled when there are no beats',
        (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _host(_panel(beatsInClip: 0, onSyncCuts: () => tapped = true)),
      );

      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(tapped, isFalse);
    });

    testWidgets('cut button fires when beats are present', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _host(
          _panel(
            analysis: _analysis,
            beatsInClip: 3,
            onSyncCuts: () => tapped = true,
          ),
        ),
      );

      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(tapped, isTrue);
    });

    testWidgets('cut button is disabled while a sync runs', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _host(
          _panel(
            analysis: _analysis,
            beatsInClip: 3,
            syncing: true,
            onSyncCuts: () => tapped = true,
          ),
        ),
      );

      expect(find.text('Cutting…'), findsOneWidget);
      await tester.tap(find.byType(FilledButton));
      await tester.pump();
      expect(tapped, isFalse);
    });

    testWidgets('sensitivity slider is disabled while loading', (tester) async {
      await tester.pumpWidget(_host(_panel(loading: true)));

      final slider = tester.widget<Slider>(find.byType(Slider));
      expect(slider.onChanged, isNull);
    });

    testWidgets('dragging sensitivity commits a new value', (tester) async {
      double? committed;
      await tester.pumpWidget(
        _host(
          _panel(
            analysis: _analysis,
            beatsInClip: 3,
            sensitivity: 0.2,
            onSensitivityCommit: (v) => committed = v,
          ),
        ),
      );

      await tester.drag(find.byType(Slider), const Offset(80, 0));
      await tester.pump();

      expect(committed, isNotNull);
      expect(committed, greaterThan(0.2));
    });
  });
}
