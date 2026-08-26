import 'package:flutter/material.dart';
import 'package:flutter_starter_kit/core/api/api_result.dart';
import 'package:flutter_starter_kit/core/services/permission_service.dart';
import 'package:flutter_starter_kit/core/theme/editor_home_theme.dart';
import 'package:flutter_starter_kit/features/editor/data/i_mic_recorder.dart';
import 'package:flutter_starter_kit/features/editor/widgets/editor_audio_record_panel.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeMicRecorder implements IMicRecorder {
  String? lastPath;

  @override
  Future<void> start({required String filePath}) async {
    lastPath = filePath;
  }

  @override
  Future<String?> stop() async => lastPath;

  @override
  Future<void> cancel() async {}

  @override
  Future<void> dispose() async {}
}

class _GrantMicPermission extends PermissionService {
  @override
  Future<Result<bool>> requestMicrophonePermission() async {
    return const Success(true);
  }
}

class _DenyMicPermission extends PermissionService {
  @override
  Future<Result<bool>> requestMicrophonePermission() async {
    return const Success(false);
  }
}

Widget _harness({
  required IMicRecorder recorder,
  required PermissionService permissions,
  Future<bool> Function(String path, int durationMs)? onSave,
}) {
  return MaterialApp(
    theme: ThemeData(
      extensions: const [EditorHomeTheme.dark],
    ),
    home: Scaffold(
      body: EditorAudioRecordPanel(
        onConfirm: () {},
        onBack: () {},
        onSave: onSave ?? (_, _) async => false,
        recorder: recorder,
        permissionService: permissions,
        recordingPathFactory: () => '/tmp/take.wav',
      ),
    ),
  );
}

Finder get _recordButton => find.byKey(const ValueKey('audio-record-button'));

void main() {
  testWidgets('Record panel shows timer, record, stop, cancel, and save', (
    tester,
  ) async {
    final recorder = _FakeMicRecorder();
    var savedPath = '';
    var savedMs = -1;

    await tester.pumpWidget(
      _harness(
        recorder: recorder,
        permissions: _GrantMicPermission(),
        onSave: (path, ms) async {
          savedPath = path;
          savedMs = ms;
          return true;
        },
      ),
    );

    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Tap the red button to start'), findsOneWidget);

    await tester.tap(_recordButton);
    await tester.pump();
    expect(find.textContaining('Recording'), findsOneWidget);

    await tester.tap(_recordButton);
    await tester.pump();
    expect(find.textContaining('playhead'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(savedPath, '/tmp/take.wav');
    expect(savedMs, greaterThanOrEqualTo(0));
  });

  testWidgets('Record panel shows permission denied state', (tester) async {
    await tester.pumpWidget(
      _harness(
        recorder: _FakeMicRecorder(),
        permissions: _DenyMicPermission(),
      ),
    );

    await tester.tap(_recordButton);
    await tester.pump();
    expect(
      find.textContaining('Microphone permission is required'),
      findsOneWidget,
    );
  });

  testWidgets('Cancel discards an in-progress recording', (tester) async {
    await tester.pumpWidget(
      _harness(
        recorder: _FakeMicRecorder(),
        permissions: _GrantMicPermission(),
      ),
    );

    await tester.tap(_recordButton);
    await tester.pump();
    expect(find.textContaining('Recording'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pump();
    expect(find.text('Tap the red button to start'), findsOneWidget);
  });
}
