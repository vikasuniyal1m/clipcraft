// Brush panel for video Magic Erase — paint on a still frame, then bake.

import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';
import '../../photo/models/doodle_stroke.dart';
import 'editor_tool_panel_shell.dart';

/// Lets the user brush the region to erase on [framePath].
class EditorMagicErasePanel extends StatefulWidget {
  const EditorMagicErasePanel({
    super.key,
    required this.framePath,
    required this.onConfirm,
    required this.onBack,
    this.busy = false,
  });

  final String framePath;
  final Future<void> Function(List<DoodleStroke> strokes) onConfirm;
  final VoidCallback onBack;
  final bool busy;

  @override
  State<EditorMagicErasePanel> createState() => _EditorMagicErasePanelState();
}

class _EditorMagicErasePanelState extends State<EditorMagicErasePanel> {
  final List<DoodleStroke> _strokes = [];
  double _brush = 28;

  void _start(Offset local, Size size) {
    if (widget.busy || size.width <= 0 || size.height <= 0) return;
    setState(() {
      _strokes.add(
        DoodleStroke(
          colorArgb: 0xFFFF2D55,
          strokeWidth: _brush,
          points: [
            DoodlePoint(
              (local.dx / size.width).clamp(0.0, 1.0),
              (local.dy / size.height).clamp(0.0, 1.0),
            ),
          ],
        ),
      );
    });
  }

  void _move(Offset local, Size size) {
    if (widget.busy || _strokes.isEmpty || size.width <= 0) return;
    final last = _strokes.last;
    final next = DoodlePoint(
      (local.dx / size.width).clamp(0.0, 1.0),
      (local.dy / size.height).clamp(0.0, 1.0),
    );
    setState(() {
      _strokes[_strokes.length - 1] = DoodleStroke(
        colorArgb: last.colorArgb,
        strokeWidth: last.strokeWidth,
        points: [...last.points, next],
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;
    final file = File(widget.framePath);

    return EditorToolPanelShell(
      title: 'Magic Erase',
      onBack: widget.busy ? () {} : widget.onBack,
      onConfirm: widget.busy || _strokes.isEmpty
          ? () {}
          : () => widget.onConfirm(List.unmodifiable(_strokes)),
      height: 340,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Paint what to remove, then ✓',
            style: TextStyle(fontSize: 12, color: home.actionLabelColor),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = Size(constraints.maxWidth, constraints.maxHeight);
                  return GestureDetector(
                    onPanStart: (d) => _start(d.localPosition, size),
                    onPanUpdate: (d) => _move(d.localPosition, size),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (file.existsSync())
                          // Fill the hit-box so brush coords match image space.
                          Image.file(file, fit: BoxFit.fill)
                        else
                          const ColoredBox(color: Colors.black26),
                        CustomPaint(
                          painter: _EraseStrokePainter(strokes: _strokes),
                        ),
                        if (widget.busy)
                          const ColoredBox(
                            color: Color(0x66000000),
                            child: Center(
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('Brush', style: TextStyle(color: home.actionLabelColor)),
              Expanded(
                child: Slider(
                  value: _brush,
                  min: 12,
                  max: 64,
                  onChanged: widget.busy
                      ? null
                      : (v) => setState(() => _brush = v),
                ),
              ),
              TextButton(
                onPressed: widget.busy || _strokes.isEmpty
                    ? null
                    : () => setState(_strokes.clear),
                child: const Text('Clear'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EraseStrokePainter extends CustomPainter {
  _EraseStrokePainter({required this.strokes});

  final List<DoodleStroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xAAFF2D55)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;
      paint.strokeWidth = stroke.strokeWidth;
      final path = Path()
        ..moveTo(
          stroke.points.first.x * size.width,
          stroke.points.first.y * size.height,
        );
      for (var i = 1; i < stroke.points.length; i++) {
        path.lineTo(
          stroke.points[i].x * size.width,
          stroke.points[i].y * size.height,
        );
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _EraseStrokePainter oldDelegate) =>
      oldDelegate.strokes != strokes;
}
