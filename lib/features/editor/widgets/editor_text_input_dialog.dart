// Text input dialog for creating/editing text layers.

import 'package:flutter/material.dart';

import '../../../core/theme/editor_home_theme.dart';

/// Result from text input dialog.
class TextInputDialogResult {
  const TextInputDialogResult({
    required this.text,
    this.confirmed = true,
  });

  final String text;
  final bool confirmed;
}

/// Dialog for entering text content.
Future<TextInputDialogResult?> showEditorTextInputDialog({
  required BuildContext context,
  String initialText = '',
  String title = 'Add Text',
}) {
  return showDialog<TextInputDialogResult>(
    context: context,
    builder: (context) => _EditorTextInputDialog(
      initialText: initialText,
      title: title,
    ),
  );
}

class _EditorTextInputDialog extends StatefulWidget {
  const _EditorTextInputDialog({
    required this.initialText,
    required this.title,
  });

  final String initialText;
  final String title;

  @override
  State<_EditorTextInputDialog> createState() => _EditorTextInputDialogState();
}

class _EditorTextInputDialogState extends State<_EditorTextInputDialog> {
  late final TextEditingController _controller;
  bool _isEmpty = true;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialText);
    _isEmpty = widget.initialText.isEmpty;
    _controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    setState(() {
      _isEmpty = _controller.text.trim().isEmpty;
    });
  }

  void _confirm() {
    if (_isEmpty) return;
    Navigator.of(context).pop(
      TextInputDialogResult(text: _controller.text.trim()),
    );
  }

  void _cancel() {
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final home = context.editorHomeTheme;

    return AlertDialog(
      backgroundColor: home.createCardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      title: Text(
        widget.title,
        style: TextStyle(
          color: home.brandTextColor,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
      content: SizedBox(
        width: 300,
        child: TextField(
          controller: _controller,
          autofocus: true,
          maxLines: 4,
          minLines: 1,
          textCapitalization: TextCapitalization.sentences,
          style: TextStyle(
            color: home.brandTextColor,
            fontSize: 16,
          ),
          decoration: InputDecoration(
            hintText: 'Enter your text...',
            hintStyle: TextStyle(
              color: home.actionLabelColor.withValues(alpha: 0.5),
              fontSize: 16,
            ),
            filled: true,
            fillColor: home.brandTextColor.withValues(alpha: 0.05),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: home.linkTextColor,
                width: 2,
              ),
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _cancel,
          child: Text(
            'Cancel',
            style: TextStyle(
              color: home.actionLabelColor,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        TextButton(
          onPressed: _isEmpty ? null : _confirm,
          child: Text(
            'Done',
            style: TextStyle(
              color: _isEmpty
                  ? home.actionLabelColor.withValues(alpha: 0.4)
                  : home.linkTextColor,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
