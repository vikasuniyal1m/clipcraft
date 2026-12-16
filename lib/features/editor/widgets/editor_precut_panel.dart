// Precut dock — Trim · Cut · Split (InShot-style).

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../projects/models/video_clip.dart';
import '../utils/timeline_layout.dart';
import 'editor_tool_panel_shell.dart';

enum PrecutTab { trim, cut, split }

/// Filmstrip-style range + tabbed Trim / Cut / Split actions.
class EditorPrecutPanel extends StatefulWidget {
  const EditorPrecutPanel({
    super.key,
    required this.clip,
    required this.onConfirm,
    required this.onBack,
    required this.onApplyTrim,
    required this.onApplyCut,
    required this.onSplit,
    required this.onStepFrame,
  });

  final VideoClip clip;
  final VoidCallback onConfirm;
  final VoidCallback onBack;
  final Future<bool> Function(int startMs, int endMs) onApplyTrim;
  final Future<bool> Function(int cutStartMs, int cutEndMs) onApplyCut;
  final Future<bool> Function() onSplit;
  final ValueChanged<int> onStepFrame;

  @override
  State<EditorPrecutPanel> createState() => _EditorPrecutPanelState();
}

class _EditorPrecutPanelState extends State<EditorPrecutPanel> {
  PrecutTab _tab = PrecutTab.trim;
  late RangeValues _range;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _syncFromClip(widget.clip);
  }

  @override
  void didUpdateWidget(covariant EditorPrecutPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clip.id != widget.clip.id ||
        oldWidget.clip.trimStartMs != widget.clip.trimStartMs ||
        oldWidget.clip.effectiveTrimEndMs != widget.clip.effectiveTrimEndMs ||
        oldWidget.clip.sourceDurationMs != widget.clip.sourceDurationMs) {
      _syncFromClip(widget.clip);
    }
  }

  void _syncFromClip(VideoClip clip) {
    final maxMs = clip.sourceDurationMs.toDouble().clamp(1, 1 << 30);
    if (_tab == PrecutTab.cut) {
      final mid = (clip.trimStartMs + clip.effectiveTrimEndMs) / 2;
      final half = (clip.trimmedSourceDurationMs / 6).clamp(
        kMinTrimDurationMs.toDouble(),
        clip.trimmedSourceDurationMs / 3,
      );
      _range = RangeValues(
        (mid - half).clamp(clip.trimStartMs.toDouble(), maxMs),
        (mid + half).clamp(0, clip.effectiveTrimEndMs.toDouble()),
      );
    } else {
      _range = RangeValues(
        clip.trimStartMs.toDouble(),
        clip.effectiveTrimEndMs.toDouble().clamp(0, maxMs),
      );
    }
  }

  String _fmt(double ms) {
    final total = (ms / 1000).clamp(0, 1e9);
    final m = total ~/ 60;
    final s = total - m * 60;
    return '$m:${s.toStringAsFixed(1).padLeft(4, '0')}';
  }

  Future<void> _apply() async {
    if (_busy) return;
    setState(() => _busy = true);
    var ok = true;
    switch (_tab) {
      case PrecutTab.trim:
        ok = await widget.onApplyTrim(
          _range.start.round(),
          _range.end.round(),
        );
      case PrecutTab.cut:
        ok = await widget.onApplyCut(
          _range.start.round(),
          _range.end.round(),
        );
      case PrecutTab.split:
        ok = await widget.onSplit();
    }
    if (mounted) setState(() => _busy = false);
    if (ok && mounted) widget.onConfirm();
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final accent = home.linkTextColor;
    final text = home.brandTextColor;
    final maxMs = widget.clip.sourceDurationMs.toDouble().clamp(1, 1 << 30);
    final keptMs = _tab == PrecutTab.cut
        ? (widget.clip.trimmedSourceDurationMs -
                (_range.end - _range.start).round())
            .clamp(0, widget.clip.sourceDurationMs)
        : (_range.end - _range.start).round();

    return EditorToolPanelShell(
      title: 'Precut',
      onBack: onBackSafe,
      onConfirm: _busy ? () {} : _apply,
      height: 220,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                for (final tab in PrecutTab.values)
                  Expanded(
                    child: InkWell(
                      onTap: _busy
                          ? null
                          : () => setState(() {
                                _tab = tab;
                                _syncFromClip(widget.clip);
                              }),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(
                          children: [
                            Text(
                              switch (tab) {
                                PrecutTab.trim => 'Trim',
                                PrecutTab.cut => 'Cut',
                                PrecutTab.split => 'Split',
                              },
                              style: TextStyle(
                                color: _tab == tab
                                    ? text
                                    : text.withValues(alpha: 0.55),
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              height: 2,
                              decoration: BoxDecoration(
                                color: _tab == tab
                                    ? accent
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            if (_tab == PrecutTab.split)
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Split at playhead into two clips',
                      style: TextStyle(
                        color: text.withValues(alpha: 0.7),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: _busy ? null : _apply,
                      icon: const Icon(Icons.call_split_rounded, size: 18),
                      label: Text(_busy ? 'Splitting…' : 'Split'),
                    ),
                  ],
                ),
              )
            else ...[
              Row(
                children: [
                  Text(
                    _fmt(_range.start),
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      decoration: TextDecoration.underline,
                      decorationColor: accent,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _tab == PrecutTab.cut ? 'Cut out' : 'Keep',
                    style: TextStyle(
                      color: text.withValues(alpha: 0.55),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _fmt(_range.end),
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      decoration: TextDecoration.underline,
                      decorationColor: accent,
                    ),
                  ),
                ],
              ),
              RangeSlider(
                values: RangeValues(
                  _range.start.clamp(0, maxMs),
                  _range.end.clamp(0, maxMs),
                ),
                min: 0,
                max: maxMs,
                divisions: maxMs >= kMinTrimDurationMs
                    ? ((maxMs - kMinTrimDurationMs) / 100).round().clamp(1, 500)
                    : null,
                activeColor: _tab == PrecutTab.cut
                    ? home.actionLabelColor.withValues(alpha: 0.45)
                    : accent,
                onChanged: _busy
                    ? null
                    : (v) {
                        final clamped = clampTrimRange(
                          clip: widget.clip.copyWith(
                            trimStartMs: 0,
                            trimEndMs: widget.clip.sourceDurationMs,
                          ),
                          startMs: v.start.round(),
                          endMs: v.end.round(),
                        );
                        setState(() {
                          _range = RangeValues(
                            clamped.startMs.toDouble(),
                            clamped.endMs.toDouble(),
                          );
                        });
                      },
              ),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Previous frame',
                    onPressed: _busy ? null : () => widget.onStepFrame(-33),
                    icon: Icon(
                      Icons.skip_previous_rounded,
                      color: text.withValues(alpha: 0.75),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next frame',
                    onPressed: _busy ? null : () => widget.onStepFrame(33),
                    icon: Icon(
                      Icons.skip_next_rounded,
                      color: text.withValues(alpha: 0.75),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Total ${_fmt(keptMs.toDouble())}',
                    style: TextStyle(
                      color: text.withValues(alpha: 0.65),
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  void onBackSafe() {
    if (!_busy) widget.onBack();
  }
}
