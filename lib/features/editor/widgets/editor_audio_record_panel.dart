// Audio → Record panel — permission, timer, record / stop / cancel / save.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/api/api_result.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/editor_home_theme.dart';
import '../../../core/widgets/custom_dialog.dart';
import '../data/device_mic_recorder.dart';
import '../data/i_mic_recorder.dart';
import '../utils/timeline_layout.dart';
import 'editor_tool_panel_shell.dart';

enum _RecordPhase { idle, recording, stopped, denied, error }

/// Inline Record chrome under the preview (reuses [EditorToolPanelShell]).
class EditorAudioRecordPanel extends StatefulWidget {
  const EditorAudioRecordPanel({
    super.key,
    required this.onConfirm,
    required this.onBack,
    required this.onSave,
    this.onElapsed,
    this.onStarted,
    this.onStopped,
    this.onDiscard,
    this.recorder,
    this.permissionService,
    this.recordingPathFactory,
  });

  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final Future<bool> Function(String path, int durationMs) onSave;
  final ValueChanged<int>? onElapsed;

  /// Recording actually began — anchor the live take at the playhead.
  final VoidCallback? onStarted;

  /// Recording stopped with the final length (take not saved yet).
  final ValueChanged<int>? onStopped;

  /// Take was cancelled or the panel closed — drop the live preview.
  final VoidCallback? onDiscard;
  final IMicRecorder? recorder;
  final PermissionService? permissionService;

  /// Override temp file location (widget tests).
  final String Function()? recordingPathFactory;

  @override
  State<EditorAudioRecordPanel> createState() => _EditorAudioRecordPanelState();
}

class _EditorAudioRecordPanelState extends State<EditorAudioRecordPanel> {
  late final IMicRecorder _recorder;
  late final PermissionService _permissions;

  _RecordPhase _phase = _RecordPhase.idle;
  bool _permanentlyDenied = false;
  bool _saving = false;
  String? _errorMessage;
  String? _filePath;
  int _elapsedMs = 0;
  DateTime? _startedAt;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _recorder = widget.recorder ?? DeviceMicRecorder();
    _permissions = widget.permissionService ?? const PermissionService();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    unawaited(_recorder.cancel());
    unawaited(_recorder.dispose());
    super.dispose();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final started = _startedAt;
      if (started == null || !mounted) return;
      setState(() {
        _elapsedMs = DateTime.now().difference(started).inMilliseconds;
      });
      widget.onElapsed?.call(_elapsedMs);
    });
  }

  Future<void> _onRecord() async {
    final permission = await _permissions.requestMicrophonePermission();
    if (!mounted) return;
    switch (permission) {
      case Failure(:final message, :final code):
        setState(() {
          _phase = _RecordPhase.denied;
          _permanentlyDenied = code == 'PERMISSION_PERMANENTLY_DENIED';
          _errorMessage = message;
        });
        if (_permanentlyDenied) {
          final open = await showCustomDialog(
            context: context,
            title: 'Microphone access needed',
            message:
                'Microphone permission is turned off. Open Settings to allow '
                'recording so you can add a voice clip.',
            confirmLabel: 'Open Settings',
            cancelLabel: 'Not now',
          );
          if (open == true) {
            await _permissions.openAppSettingsPage();
          }
        }
        return;
      case Success(:final data):
        if (!data) {
          setState(() {
            _phase = _RecordPhase.denied;
            _permanentlyDenied = false;
            _errorMessage = 'Microphone permission is required to record.';
          });
          return;
        }
    }

    try {
      final path = widget.recordingPathFactory?.call() ??
          p.join(
            (await getTemporaryDirectory()).path,
            'voice_${DateTime.now().millisecondsSinceEpoch}.wav',
          );
      await _recorder.start(filePath: path);
      if (!mounted) return;
      widget.onStarted?.call();
      setState(() {
        _phase = _RecordPhase.recording;
        _filePath = path;
        _elapsedMs = 0;
        _startedAt = DateTime.now();
        _errorMessage = null;
      });
      _startTicker();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _RecordPhase.error;
        _errorMessage = 'Could not start recording. Please try again.';
      });
    }
  }

  Future<void> _onStop() async {
    _ticker?.cancel();
    try {
      final path = await _recorder.stop();
      if (!mounted) return;
      final elapsed = _elapsedMs;
      setState(() {
        _phase = _RecordPhase.stopped;
        if (path != null && path.isNotEmpty) _filePath = path;
        _elapsedMs = elapsed;
        _startedAt = null;
      });
      widget.onStopped?.call(elapsed);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _RecordPhase.error;
        _errorMessage = 'Could not stop recording. Please try again.';
      });
    }
  }

  Future<void> _discardFile() async {
    _ticker?.cancel();
    widget.onDiscard?.call();
    final path = _filePath;
    _filePath = null;
    try {
      await _recorder.cancel();
    } catch (_) {}
    if (path != null) {
      final file = File(path);
      if (file.existsSync()) {
        try {
          await file.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> _onCancel() async {
    await _discardFile();
    if (!mounted) return;
    setState(() {
      _phase = _RecordPhase.idle;
      _elapsedMs = 0;
      _startedAt = null;
      _errorMessage = null;
      _saving = false;
    });
  }

  Future<void> _onSave() async {
    final path = _filePath;
    if (path == null || _saving) return;
    setState(() => _saving = true);
    final ok = await widget.onSave(path, _elapsedMs);
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) {
      widget.onConfirm();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not add the recording to the timeline.'),
        ),
      );
    }
  }

  Future<void> _close() async {
    await _discardFile();
    if (!mounted) return;
    widget.onBack();
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final canSave = _phase == _RecordPhase.stopped && !_saving;
    final canCancel = _phase == _RecordPhase.recording ||
        _phase == _RecordPhase.stopped ||
        _phase == _RecordPhase.error;

    return EditorToolPanelShell(
      title: 'Record',
      onBack: () => unawaited(_close()),
      onConfirm: () {
        if (_phase == _RecordPhase.stopped && !_saving) {
          unawaited(_onSave());
        } else {
          unawaited(_close());
        }
      },
      height: 188,
      child: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              formatPreciseDurationMs(_elapsedMs),
              style: TextStyle(
                color: home.brandTextColor,
                fontSize: 28,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _statusLabel(),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: home.actionLabelColor,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: canCancel ? () => unawaited(_onCancel()) : null,
                    child: Text(
                      'Cancel',
                      style: TextStyle(
                        color: canCancel
                            ? home.actionLabelColor
                            : home.actionLabelColor.withValues(alpha: 0.4),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                _RecordButton(
                  phase: _phase,
                  busy: _saving,
                  color: const Color(0xFFEF4444),
                  onTap: _saving
                      ? null
                      : () {
                          if (_phase == _RecordPhase.recording) {
                            unawaited(_onStop());
                          } else if (_phase == _RecordPhase.denied &&
                              _permanentlyDenied) {
                            unawaited(_permissions.openAppSettingsPage());
                          } else {
                            unawaited(_onRecord());
                          }
                        },
                ),
                Expanded(
                  child: TextButton(
                    onPressed: canSave ? () => unawaited(_onSave()) : null,
                    child: _saving
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: home.linkTextColor,
                            ),
                          )
                        : Text(
                            'Save',
                            style: TextStyle(
                              color: canSave
                                  ? home.linkTextColor
                                  : home.actionLabelColor.withValues(alpha: 0.4),
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _statusLabel() {
    switch (_phase) {
      case _RecordPhase.idle:
        return 'Tap the red button to start';
      case _RecordPhase.recording:
        return 'Recording… tap to stop';
      case _RecordPhase.stopped:
        return 'Save to add at the playhead';
      case _RecordPhase.denied:
        return _permanentlyDenied
            ? 'Microphone blocked — open Settings'
            : (_errorMessage ?? 'Microphone permission is required');
      case _RecordPhase.error:
        return _errorMessage ?? 'Recording failed. Tap to retry';
    }
  }
}

class _RecordButton extends StatelessWidget {
  const _RecordButton({
    required this.phase,
    required this.busy,
    required this.color,
    required this.onTap,
  });

  final _RecordPhase phase;
  final bool busy;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final recording = phase == _RecordPhase.recording;
    final tooltip = switch (phase) {
      _RecordPhase.recording => 'Stop',
      _RecordPhase.denied => 'Request permission',
      _ => 'Record',
    };

    return Tooltip(
      message: tooltip,
      child: Material(
        color: color,
        shape: const CircleBorder(),
        child: InkWell(
          key: const ValueKey('audio-record-button'),
          customBorder: const CircleBorder(),
          onTap: busy ? null : onTap,
          child: SizedBox(
            width: 64,
            height: 64,
            child: Center(
              child: recording
                  ? Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    )
                  : const Icon(
                      Icons.mic_rounded,
                      color: Colors.white,
                      size: 30,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
