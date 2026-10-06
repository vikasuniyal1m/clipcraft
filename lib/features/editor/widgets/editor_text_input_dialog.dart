// InShot-style text composer — input field + formatting toolbar over keyboard.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/editor_home_theme.dart';

/// Result from the text composer sheet.
class TextInputDialogResult {
  const TextInputDialogResult({
    required this.text,
    this.confirmed = true,
    this.openStyle = false,
    this.openAnimation = false,
    this.openFonts = false,
  });

  final String text;
  final bool confirmed;

  /// After add, jump into style / animation / fonts panel.
  final bool openStyle;
  final bool openAnimation;
  final bool openFonts;
}

/// Opens the InShot-like text composer (auto-focuses keyboard).
Future<TextInputDialogResult?> showEditorTextInputDialog({
  required BuildContext context,
  String initialText = '',
  String title = 'Add Text',
  ValueChanged<String>? onChanged,
}) {
  final home = context.editorHomeTheme;
  return showModalBottomSheet<TextInputDialogResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.35),
    builder: (context) {
      return Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: _EditorTextComposer(
          initialText: initialText,
          title: title,
          home: home,
          onChanged: onChanged,
        ),
      );
    },
  );
}

enum _ComposerTool { keyboard, animation, color, fonts, align, more }

class _EditorTextComposer extends StatefulWidget {
  const _EditorTextComposer({
    required this.initialText,
    required this.title,
    required this.home,
    this.onChanged,
  });

  final String initialText;
  final String title;
  final EditorHomeTheme home;

  /// Fired on every keystroke so the caller can mirror the text onto a
  /// live, draggable overlay on the canvas while the user types.
  final ValueChanged<String>? onChanged;

  @override
  State<_EditorTextComposer> createState() => _EditorTextComposerState();
}

class _EditorTextComposerState extends State<_EditorTextComposer> {
  late final TextEditingController _controller;
  late final FocusNode _focus;
  _ComposerTool _tool = _ComposerTool.keyboard;
  TextAlign _align = TextAlign.center;
  bool _isEmpty = true;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
    _isEmpty = widget.initialText.trim().isEmpty;
    _controller.addListener(_onTextChanged);
    _focus = FocusNode();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    setState(() => _isEmpty = _controller.text.trim().isEmpty);
    widget.onChanged?.call(_controller.text);
  }

  void _confirm({
    bool openStyle = false,
    bool openAnimation = false,
    bool openFonts = false,
  }) {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      // InShot still allows empty cancel; require some text to confirm.
      HapticFeedback.selectionClick();
      return;
    }
    Navigator.of(context).pop(
      TextInputDialogResult(
        text: text,
        openStyle: openStyle,
        openAnimation: openAnimation,
        openFonts: openFonts,
      ),
    );
  }

  void _cancel() => Navigator.of(context).pop();

  void _selectTool(_ComposerTool tool) {
    setState(() => _tool = tool);
    if (tool == _ComposerTool.keyboard) {
      _focus.requestFocus();
      return;
    }
    // Non-keyboard tools: confirm text first (if any), then open that panel.
    if (!_isEmpty) {
      _confirm(
        openStyle: tool == _ComposerTool.color || tool == _ComposerTool.more,
        openAnimation: tool == _ComposerTool.animation,
        openFonts: tool == _ComposerTool.fonts,
      );
    } else {
      // Keep focus for typing; cycle align locally.
      if (tool == _ComposerTool.align) {
        setState(() {
          _align = switch (_align) {
            TextAlign.left => TextAlign.center,
            TextAlign.center => TextAlign.right,
            _ => TextAlign.left,
          };
        });
      }
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final home = widget.home;
    return Material(
      color: const Color(0xFF1A1A1A),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Text field row — kept slim (single line by default, like a
            // real app's composer bar) rather than a tall multi-line box.
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              child: Container(
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFF2A2A2A),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        focusNode: _focus,
                        autofocus: true,
                        maxLines: 1,
                        textAlign: _align,
                        textCapitalization: TextCapitalization.sentences,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                        cursorColor: Colors.white,
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: 'Enter text',
                          hintStyle: TextStyle(
                            color: Colors.white.withValues(alpha: 0.35),
                            fontSize: 15,
                          ),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                        ),
                        onSubmitted: (_) => _confirm(),
                      ),
                    ),
                    if (!_isEmpty)
                      IconButton(
                        tooltip: 'Clear',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        onPressed: () {
                          _controller.clear();
                          _focus.requestFocus();
                        },
                        icon: Icon(
                          Icons.cancel_rounded,
                          color: Colors.white.withValues(alpha: 0.45),
                          size: 18,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            // Formatting toolbar (InShot: X · tools · ✓)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Cancel',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                    onPressed: _cancel,
                    icon: const Icon(Icons.close_rounded, color: Colors.white, size: 20),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _toolBtn(
                            Icons.keyboard_rounded,
                            _ComposerTool.keyboard,
                          ),
                          _toolBtn(
                            Icons.animation_rounded,
                            _ComposerTool.animation,
                          ),
                          _toolBtn(
                            Icons.color_lens_rounded,
                            _ComposerTool.color,
                          ),
                          _toolBtn(
                            Icons.text_fields_rounded,
                            _ComposerTool.fonts,
                            label: 'Aa',
                          ),
                          _toolBtn(
                            _alignIcon,
                            _ComposerTool.align,
                          ),
                          _toolBtn(
                            Icons.tune_rounded,
                            _ComposerTool.more,
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Done',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                    onPressed: _isEmpty ? null : () => _confirm(),
                    icon: Icon(
                      Icons.check_rounded,
                      color: _isEmpty
                          ? Colors.white.withValues(alpha: 0.3)
                          : home.linkTextColor,
                      size: 24,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData get _alignIcon => switch (_align) {
        TextAlign.left => Icons.format_align_left_rounded,
        TextAlign.right => Icons.format_align_right_rounded,
        _ => Icons.format_align_center_rounded,
      };

  Widget _toolBtn(IconData icon, _ComposerTool tool, {String? label}) {
    final selected = _tool == tool;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _selectTool(tool),
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? Colors.white.withValues(alpha: 0.12)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: label != null
              ? Text(
                  label,
                  style: TextStyle(
                    color: selected ? Colors.white : Colors.white70,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                )
              : Icon(
                  icon,
                  size: 19,
                  color: selected ? Colors.white : Colors.white70,
                ),
        ),
      ),
    );
  }
}
